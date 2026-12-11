function exp_noise_aug_eval()
%EXP_NOISE_AUG_EVAL  Robustness of the noise-augmented MLP (band-pass ON).
%
%   Test split only. Same noise conditions as s05 (5 noise models x 5 SNRs),
%   but only the band-pass ON state, so the table has 25 rows. Features are
%   recomputed after the noise is added. The saved clean model is never
%   changed or retrained here.
%
%   Writes:
%     results/tables/noise_robustness_noiseaug.csv
%     results/figures/accuracy_vs_snr_noiseaug.png  (clean model vs this one)

cfg = config();
rng(cfg.seed);

S = load(cfg.features_mat);
tmp = load(cfg.model_mlp_noiseaug_file);
model = tmp.model;                         % saved as model_mlp_noiseaug.mat
is_test = strcmp(S.split, 'test') & S.aug == 0;
idx = find(is_test);
ytrue = cellstr(S.y(idx));
Xclean = S.X(idx, :);

% Clean reference for this model, from the features saved by s02.
[label_clean, ~] = predict_features(Xclean, model, cfg);
acc_clean = mean(strcmp(label_clean, ytrue));
fprintf('Noise-augmented MLP, clean test accuracy: %.4f\n', acc_clean);

fprintf('Loading %d test clips ...\n', numel(idx));
clips = cell(numel(idx), 1);
for k = 1:numel(idx)
    clips{k} = load_audio(fullfile(cfg.root, S.filepath{idx(k)}), cfg);
end

conditions = conditions_list(cfg);
snr_list = cfg.snr_db_list;
T = table(cell(numel(snr_list) * size(conditions, 1), 1), ...
    zeros(numel(snr_list) * size(conditions, 1), 1), ...
    zeros(numel(snr_list) * size(conditions, 1), 1), ...
    zeros(numel(snr_list) * size(conditions, 1), 1), ...
    zeros(numel(snr_list) * size(conditions, 1), 1), ...
    'VariableNames', {'model', 'm', 'snr_db', 'use_filter', 'accuracy'});

fprintf('Evaluating %d noise conditions (band-pass on) ...\n', height(T));
row = 0;
for c = 1:size(conditions, 1)
    for snr = snr_list
        X = zeros(numel(clips), cfg.N_FEATURES);
        for i = 1:numel(clips)
            y = add_noise(clips{i}, snr, conditions{c, 1}, conditions{c, 2}, cfg);
            X(i, :) = extract_features(y, cfg);
        end
        [label, ~] = predict_features(X, model, cfg);
        row = row + 1;
        T.model{row} = conditions{c, 1};
        T.m(row) = conditions{c, 2};
        T.snr_db(row) = snr;
        T.use_filter(row) = 1;
        T.accuracy(row) = mean(strcmp(label, ytrue));
    end
end

writetable(T, cfg.noise_robustness_noiseaug_csv);
fprintf('Table written to %s (%d rows)\n', cfg.noise_robustness_noiseaug_csv, height(T));

plot_noiseaug_compare();
end

% -------------------------------------------------------------------------
function conditions = conditions_list(cfg)
%One row per (model, m); Gaussian and Rayleigh ignore m.
conditions = {};
for k = 1:numel(cfg.noise_models)
    name = cfg.noise_models{k};
    if strcmp(name, 'nakagami')
        for m = cfg.nakagami_m
            conditions(end + 1, :) = {name, m}; %#ok<AGROW>
        end
    else
        conditions(end + 1, :) = {name, NaN}; %#ok<AGROW>
    end
end
end
