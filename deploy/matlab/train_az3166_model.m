function train_az3166_model(varargin)
%TRAIN_AZ3166_MODEL  Train and export the float32 MLP for the AZ3166.
%
%   train_az3166_model()
%   train_az3166_model('skip_noise_test', true)
%   train_az3166_model('force_recompute', true)
%
%   This script builds the model that deploy/az3166/ actually runs, using the
%   SAME preprocessing the firmware does:
%
%     int16 capture -> DC removal + peak normalize -> causal forward-only
%     band-pass -> 63 features with active-frame gating (deploy_features.m)
%     -> z-score -> MLP
%
%   Why a separate script: the project pipeline (src/extract_features.m) uses
%   the zero-phase forward-backward filter and float64. The device cannot run
%   that filter (it needs the whole clip and a second pass) and has no room
%   for float64 maths at speed. A model trained on the zero-phase features
%   would therefore see different numbers on the device. This script trains on
%   the causal, active-gated features, so training and deployment agree.
%
%   Training data combines:
%     - every TRAIN row (clean and its project-augmented copy)
%     - one noisy copy of each TRAIN row (cfg.noise_models)
%     - cfg.deploy_dom_aug_copies synthetic microphone/room/channel copies of
%       each TRAIN row (deploy_domain_augment.m)
%   Validation and test rows are never augmented. Early stopping uses the
%   clean validation split.
%
%   Outputs
%     models/model_az3166_deploy.mat            trained model + mu/sigma
%     deploy/az3166/include/model_weights.h     float32 weights
%     deploy/az3166/include/dsp_tables.h        filter, window, mel, DCT
%     results/tables/az3166_deploy_accuracy.csv accuracy summary
%     data/processed/deploy_features_az3166.mat feature cache (gitignored)
%
%   The existing pipeline files (models/classifier.mat, data/features.mat,
%   src/*) are not modified.

opt = parse_options(varargin{:});
cfg = az3166_cfg();

%% 1. Deploy features for every row of features.mat -----------------------
S = load(cfg.features_mat);
is_train = strcmp(S.split, 'train');
train_idx = find(is_train);
is_val   = strcmp(S.split, 'val')  & S.aug == 0;
is_test  = strcmp(S.split, 'test') & S.aug == 0;
n_train_rows = numel(train_idx);
n_dom_each = cfg.deploy_dom_aug_copies;
n_dom = n_train_rows * n_dom_each;
cache_file = fullfile(cfg.processed_dir, 'deploy_features_az3166.mat');
cache_tag = sprintf('gate%.6g_min%d', cfg.active_gate_db, cfg.active_min_frames);

cache_ok = false;
if isfile(cache_file) && ~opt.force_recompute
    K = load(cache_file);
    cache_ok = isfield(K, 'cache_tag') && strcmp(K.cache_tag, cache_tag) && ...
        isfield(K, 'dom_cfg') && isequal(K.dom_cfg, cfg.deploy_dom_aug) && ...
        isfield(K, 'Xd') && isequal(size(K.Xd), size(S.X)) && ...
        isfield(K, 'Xnoisy') && ...
        isequal(size(K.Xnoisy), [n_train_rows, cfg.N_FEATURES]) && ...
        isfield(K, 'Xdom') && ...
        isequal(size(K.Xdom), [n_dom, cfg.N_FEATURES]);
    if cache_ok
        fprintf('Loading cached deploy features: %s\n', cache_file);
    else
        fprintf('Deploy feature cache is stale (feature/gate config changed); recomputing.\n');
    end
end

if ~cache_ok
    K = struct();
    K.cache_tag = cache_tag;
    K.dom_cfg = cfg.deploy_dom_aug;

    %% 1a. Clean + project-augmented rows for features.mat ----------------
    fprintf('Computing active-gated deploy features for %d clips (causal pipeline) ...\n', ...
        size(S.X, 1));
    Xd = zeros(size(S.X));
    paths = S.filepath;
    t0 = tic;
    if has_parallel_toolbox()
        try
            parfor k = 1:size(S.X, 1)
                [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
                Xd(k, :) = deploy_features(int16(round(x(:) * 32767)), cfg);
            end
        catch err
            warning('train_az3166_model:parforFallback', ...
                'parfor failed (%s); falling back to a serial loop.', err.message);
            for k = 1:size(S.X, 1)
                [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
                Xd(k, :) = deploy_features(int16(round(x(:) * 32767)), cfg);
            end
        end
    else
        for k = 1:size(S.X, 1)
            [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
            Xd(k, :) = deploy_features(int16(round(x(:) * 32767)), cfg);
            if mod(k, 250) == 0
                fprintf('  %d / %d clips (%.0f s)\n', k, size(S.X, 1), toc(t0));
            end
        end
    end
    fprintf('  clean features done in %.1f s\n', toc(t0));
    K.Xd = Xd;
    save(cache_file, '-struct', 'K');

    %% 1b. One noisy copy per TRAIN row ------------------------------------
    fprintf('Building %d noisy training copies ...\n', n_train_rows);
    Xnoisy = zeros(n_train_rows, cfg.N_FEATURES);
    t0 = tic;
    if has_parallel_toolbox()
        try
            parfor j = 1:n_train_rows
                k = train_idx(j);
                [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
                rng(cfg.seed + k);
                name = cfg.noise_models{randi(numel(cfg.noise_models))};
                m = NaN;
                if strcmp(name, 'nakagami')
                    m = cfg.nakagami_m(randi(numel(cfg.nakagami_m)));
                end
                snr = cfg.noise_aug_snr_min + ...
                    (cfg.noise_aug_snr_max - cfg.noise_aug_snr_min) * rand;
                y = add_noise(x, snr, name, m, cfg);
                Xnoisy(j, :) = deploy_features(int16(round(y(:) * 32767)), cfg);
            end
        catch err
            warning('train_az3166_model:parforFallback', ...
                'parfor failed (%s); falling back to a serial loop.', err.message);
            for j = 1:n_train_rows
                k = train_idx(j);
                [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
                rng(cfg.seed + k);
                name = cfg.noise_models{randi(numel(cfg.noise_models))};
                m = NaN;
                if strcmp(name, 'nakagami')
                    m = cfg.nakagami_m(randi(numel(cfg.nakagami_m)));
                end
                snr = cfg.noise_aug_snr_min + ...
                    (cfg.noise_aug_snr_max - cfg.noise_aug_snr_min) * rand;
                y = add_noise(x, snr, name, m, cfg);
                Xnoisy(j, :) = deploy_features(int16(round(y(:) * 32767)), cfg);
            end
        end
    else
        for j = 1:n_train_rows
            k = train_idx(j);
            [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
            rng(cfg.seed + k);
            name = cfg.noise_models{randi(numel(cfg.noise_models))};
            m = NaN;
            if strcmp(name, 'nakagami')
                m = cfg.nakagami_m(randi(numel(cfg.nakagami_m)));
            end
            snr = cfg.noise_aug_snr_min + ...
                (cfg.noise_aug_snr_max - cfg.noise_aug_snr_min) * rand;
            y = add_noise(x, snr, name, m, cfg);
            Xnoisy(j, :) = deploy_features(int16(round(y(:) * 32767)), cfg);
            if mod(j, 250) == 0
                fprintf('  %d / %d noisy copies (%.0f s)\n', j, n_train_rows, toc(t0));
            end
        end
    end
    fprintf('  noisy features done in %.1f s\n', toc(t0));
    K.Xnoisy = Xnoisy;
    save(cache_file, '-struct', 'K');

    %% 1c. Synthetic microphone/room/channel copies ------------------------
    fprintf('Building %d domain-augmented copies (%d per train row) ...\n', ...
        n_dom, n_dom_each);
    Xdom_cell = cell(n_train_rows, 1);
    t0 = tic;
    if has_parallel_toolbox()
        try
            parfor j = 1:n_train_rows
                k = train_idx(j);
                [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
                drow = zeros(n_dom_each, cfg.N_FEATURES);
                for c = 1:n_dom_each
                    rng(cfg.seed + cfg.deploy_dom_aug_seed_base * j + ...
                    cfg.deploy_dom_aug_seed_step * c);
                    xa = deploy_domain_augment(x, cfg);
                    drow(c, :) = deploy_features( ...
                        int16(round(xa(:) * 32767)), cfg);
                end
                Xdom_cell{j} = drow;
            end
        catch err
            warning('train_az3166_model:parforFallback', ...
                'parfor failed (%s); falling back to a serial loop.', err.message);
            for j = 1:n_train_rows
                k = train_idx(j);
                [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
                drow = zeros(n_dom_each, cfg.N_FEATURES);
                for c = 1:n_dom_each
                    rng(cfg.seed + cfg.deploy_dom_aug_seed_base * j + ...
                    cfg.deploy_dom_aug_seed_step * c);
                    xa = deploy_domain_augment(x, cfg);
                    drow(c, :) = deploy_features( ...
                        int16(round(xa(:) * 32767)), cfg);
                end
                Xdom_cell{j} = drow;
            end
        end
    else
        for j = 1:n_train_rows
            k = train_idx(j);
            [x, ~] = load_audio(fullfile(cfg.root, paths{k}), cfg);
            drow = zeros(n_dom_each, cfg.N_FEATURES);
            for c = 1:n_dom_each
                rng(cfg.seed + cfg.deploy_dom_aug_seed_base * j + ...
                    cfg.deploy_dom_aug_seed_step * c);
                xa = deploy_domain_augment(x, cfg);
                drow(c, :) = deploy_features( ...
                    int16(round(xa(:) * 32767)), cfg);
            end
            Xdom_cell{j} = drow;
            if mod(j, 250) == 0
                fprintf('  %d / %d domain-augmented rows (%.0f s)\n', ...
                    j, n_train_rows, toc(t0));
            end
        end
    end
    K.Xdom = vertcat(Xdom_cell{:});
    fprintf('  domain-augmented features done in %.1f s\n', toc(t0));
    save(cache_file, '-struct', 'K');
end
Xd = K.Xd;
Xnoisy = K.Xnoisy;
Xdom = K.Xdom;

%% 2. Train the [64 32] tansig MLP with L2 + clean-validation early stop --
y_train = S.y(train_idx);
idx_dom = repelem((1:n_train_rows)', n_dom_each);
y_dom = S.y(train_idx(idx_dom));
X = [Xd(train_idx, :); Xnoisy; Xdom];
y = [y_train; y_train; y_dom];
fprintf('Training the deployment MLP on %d rows ...\n', size(X, 1));
rng(cfg.seed);
model = train_deploy_mlp(X, y, cfg, Xd(is_val, :), S.y(is_val));
fprintf('Model type: %s\n', model.model_type);

save(fullfile(cfg.models_dir, 'model_az3166_deploy.mat'), 'model');

%% 3. Accuracy on the gated causal pipeline -------------------------------
val_acc  = accuracy(Xd(is_val, :),  S.y(is_val),  model, cfg);
test_acc = accuracy(Xd(is_test, :), S.y(is_test), model, cfg);
fprintf('Clean accuracy (gated causal features): validation %.4f, test %.4f\n', ...
    val_acc, test_acc);
if test_acc < cfg.accuracy_gate
    error('train_az3166_model:gate', ...
        'Clean test accuracy %.4f is below the hard gate %.2f.', ...
        test_acc, cfg.accuracy_gate);
end
if test_acc < cfg.accuracy_target
    warning('train_az3166_model:target', ...
        'Clean test accuracy %.4f is below the target %.2f.', ...
        test_acc, cfg.accuracy_target);
end

%% 4. Noise robustness of the exported model (gaussian, band-pass ON) -----
rows = {};
if ~opt.skip_noise_test
    test_idx = find(is_test);
    for snr = cfg.snr_db_list
        acc = zeros(1, numel(test_idx));
        for j = 1:numel(test_idx)
            k = test_idx(j);
            [x, ~] = load_audio(fullfile(cfg.root, S.filepath{k}), cfg);
            rng(cfg.seed + k);
            yn = add_noise(x, snr, 'gaussian', NaN, cfg);
            fv = deploy_features(int16(round(yn(:) * 32767)), cfg);
            [lab, ~] = predict_features(fv, model, cfg);
            acc(j) = strcmp(lab{1}, char(S.y(k)));
        end
        a = mean(acc);
        fprintf('  noisy test accuracy, gaussian %+d dB: %.4f\n', snr, a);
        rows(end + 1, :) = {sprintf('gaussian_%d', snr), a}; %#ok<AGROW>
    end
end

%% 5. Export the float32 headers ------------------------------------------
export_az3166_headers(model, cfg, test_acc, val_acc, size(X, 1));

%% 6. Write the accuracy summary ------------------------------------------
out = fullfile(cfg.tables_dir, 'az3166_deploy_accuracy.csv');
fid = fopen(out, 'w');
fprintf(fid, 'condition,accuracy\n');
fprintf(fid, 'clean_val,%.6f\n', val_acc);
fprintf(fid, 'clean_test,%.6f\n', test_acc);
for r = 1:size(rows, 1)
    fprintf(fid, '%s,%.6f\n', rows{r, 1}, rows{r, 2});
end
fclose(fid);
fprintf('Wrote %s\n', out);
fprintf('Done. Model: %s\n', 'models/model_az3166_deploy.mat');
end

% -------------------------------------------------------------------------
function acc = accuracy(X, y, model, cfg)
[lab, ~] = predict_features(X, model, cfg);
acc = mean(strcmp(lab, cellstr(y)));
end

% -------------------------------------------------------------------------
function tf = has_parallel_toolbox()
tf = ~isempty(ver('parallel')) && license('test', 'Distrib_Computing_Toolbox');
end

% -------------------------------------------------------------------------
function opt = parse_options(varargin)
opt.force_recompute = false;
opt.skip_noise_test = false;
for i = 1:2:numel(varargin)
    name = varargin{i};
    if ~isfield(opt, name)
        error('train_az3166_model:option', 'Unknown option "%s".', name);
    end
    opt.(name) = varargin{i + 1};
end
end
