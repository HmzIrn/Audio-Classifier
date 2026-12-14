function train_az3166_model(varargin)
%TRAIN_AZ3166_MODEL  Train and export the float32 MLP for the AZ3166.
%
%   train_az3166_model()
%   train_az3166_model('skip_noise_test', true)
%
%   This script builds the model that deploy/az3166/ actually runs, using the
%   SAME preprocessing the firmware does:
%
%     int16 capture -> DC removal + peak normalize -> causal forward-only
%     band-pass -> 63 features (deploy_features.m) -> z-score -> MLP
%
%   Why a separate script: the project pipeline (src/extract_features.m) uses
%   the zero-phase forward-backward filter and float64. The device cannot run
%   that filter (it needs the whole clip and a second pass) and has no room
%   for float64 maths at speed. A model trained on the zero-phase features
%   would therefore see different numbers on the device. This script trains on
%   the causal features, so training and deployment agree.
%
%   Training data follows scripts/exp_noise_aug_train.m (the noise-augmented
%   baseline): every TRAIN row (clean and its augmented copy) plus one noisy
%   copy of that row. Validation and test rows are never augmented.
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
cache_file = fullfile(cfg.processed_dir, 'deploy_features_az3166.mat');
if isfile(cache_file) && ~opt.force_recompute
    fprintf('Loading cached deploy features: %s\n', cache_file);
    K = load(cache_file);
    if ~isequal(size(K.Xd), size(S.X))
        error('train_az3166_model:cache', ...
            'Cache does not match features.mat. Rerun with force_recompute=true.');
    end
else
    fprintf('Computing deploy features for %d clips (causal pipeline) ...\n', ...
        size(S.X, 1));
    Xd = zeros(size(S.X));
    t0 = tic;
    for k = 1:size(S.X, 1)
        [x, ~] = load_audio(fullfile(cfg.root, S.filepath{k}), cfg);
        Xd(k, :) = deploy_features(quantize(x), cfg);
        if mod(k, 250) == 0
            fprintf('  %d / %d clips (%.0f s)\n', k, size(S.X, 1), toc(t0));
        end
    end
    K.Xd = Xd;
    save(cache_file, '-struct', 'K');
end
Xd = K.Xd;

%% 2. One noisy copy per TRAIN row (exp_noise_aug_train setup) ------------
is_train = strcmp(S.split, 'train');
train_idx = find(is_train);
if isfield(K, 'Xnoisy') && size(K.Xnoisy, 1) == numel(train_idx) && ...
        ~opt.force_recompute
    fprintf('Loading cached noisy training features.\n');
    Xnoisy = K.Xnoisy;
else
    fprintf('Building %d noisy training copies ...\n', numel(train_idx));
    Xnoisy = zeros(numel(train_idx), cfg.N_FEATURES);
    t0 = tic;
    for j = 1:numel(train_idx)
        k = train_idx(j);
        % Per-row seed: the noisy copies are reproducible and do not depend
        % on whether the clean-feature cache was reused.
        rng(cfg.seed + k);
        [x, ~] = load_audio(fullfile(cfg.root, S.filepath{k}), cfg);

        name = cfg.noise_models{randi(numel(cfg.noise_models))};
        m = NaN;
        if strcmp(name, 'nakagami')
            m = cfg.nakagami_m(randi(numel(cfg.nakagami_m)));
        end
        snr = cfg.noise_aug_snr_min + ...
            (cfg.noise_aug_snr_max - cfg.noise_aug_snr_min) * rand;

        y = add_noise(x, snr, name, m, cfg);
        Xnoisy(j, :) = deploy_features(quantize(y), cfg);
        if mod(j, 250) == 0
            fprintf('  %d / %d noisy copies (%.0f s)\n', j, ...
                numel(train_idx), toc(t0));
        end
    end
    K.Xnoisy = Xnoisy;
    save(cache_file, '-struct', 'K');
end

%% 3. Train the [64 32] tansig MLP ----------------------------------------
X = [Xd(train_idx, :); Xnoisy];
y = [S.y(train_idx); S.y(train_idx)];
fprintf('Training the noise-augmented MLP on %d rows ...\n', size(X, 1));
rng(cfg.seed);
model = train_deploy_mlp(X, y, cfg);
fprintf('Model type: %s\n', model.model_type);

save(fullfile(cfg.models_dir, 'model_az3166_deploy.mat'), 'model');

%% 4. Accuracy on the causal pipeline -------------------------------------
is_val  = strcmp(S.split, 'val')  & S.aug == 0;
is_test = strcmp(S.split, 'test') & S.aug == 0;
val_acc  = accuracy(Xd(is_val, :),  S.y(is_val),  model, cfg);
test_acc = accuracy(Xd(is_test, :), S.y(is_test), model, cfg);
fprintf('Clean accuracy (causal features): validation %.4f, test %.4f\n', ...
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

%% 5. Noise robustness of the exported model (gaussian, band-pass ON) -----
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
            fv = deploy_features(quantize(yn), cfg);
            [lab, ~] = predict_features(fv, model, cfg);
            acc(j) = strcmp(lab{1}, char(S.y(k)));
        end
        a = mean(acc);
        fprintf('  noisy test accuracy, gaussian %+d dB: %.4f\n', snr, a);
        rows(end + 1, :) = {sprintf('gaussian_%d', snr), a}; %#ok<AGROW>
    end
end

%% 6. Export the float32 headers -----------------------------------------
export_az3166_headers(model, cfg, test_acc, val_acc, size(X, 1));

%% 7. Write the accuracy summary ------------------------------------------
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
function pcm = quantize(x)
%QUANTIZE  Model the 16-bit capture: the same rounding and clipping as C.
pcm = int16(round(x(:) * 32767));
end

% -------------------------------------------------------------------------
function acc = accuracy(X, y, model, cfg)
[lab, ~] = predict_features(X, model, cfg);
acc = mean(strcmp(lab, cellstr(y)));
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
