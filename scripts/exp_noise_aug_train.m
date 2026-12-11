function exp_noise_aug_train()
%EXP_NOISE_AUG_TRAIN  Train an extra MLP with one noisy copy per train row.
%
%   This is a clearly labelled EXTRA. The pipeline contract (DECISIONS.md
%   section 5) adds noise only in the robustness tests. Here the TRAIN split
%   gets one noisy copy per row: the clean rows and their augmented copies,
%   never validation or test rows.
%
%   For each training row we pick, with the seeded generator:
%     - a random noise model from cfg.noise_models,
%     - a random Nakagami m from cfg.nakagami_m (when that model is picked),
%     - a random SNR uniform in [cfg.noise_aug_snr_min, cfg.noise_aug_snr_max].
%   The noise is added to the clip, then the features are computed with
%   extract_features, exactly as in the robustness evaluation.
%
%   Nothing is chosen on the test split. The saved clean model stays
%   untouched; this model goes to models/model_mlp_noiseaug.mat.

cfg = config();
rng(cfg.seed);

if ~isfile(cfg.features_mat)
    error('exp_noise_aug_train:noFeatures', ...
        'data/features.mat missing: run scripts/s02_extract_features.m first');
end
S = load(cfg.features_mat);

is_train = strcmp(S.split, 'train');
idx = find(is_train);
n = numel(idx);
fprintf('Training rows: %d (clean %d, augmented %d)\n', ...
    n, sum(S.aug(idx) == 0), sum(S.aug(idx) == 1));

Xnoisy = zeros(n, cfg.N_FEATURES);
for k = 1:n
    x = load_audio(fullfile(cfg.root, S.filepath{idx(k)}), cfg);

    name = cfg.noise_models{randi(numel(cfg.noise_models))};
    m = NaN;
    if strcmp(name, 'nakagami')
        m = cfg.nakagami_m(randi(numel(cfg.nakagami_m)));
    end
    snr = cfg.noise_aug_snr_min + ...
        (cfg.noise_aug_snr_max - cfg.noise_aug_snr_min) * rand;

    y = add_noise(x, snr, name, m, cfg);
    Xnoisy(k, :) = extract_features(y, cfg);

    if mod(k, 500) == 0
        fprintf('  %d / %d noisy copies\n', k, n);
    end
end

% Train on the clean/augmented rows plus their noisy copies.
X = [S.X(idx, :); Xnoisy];
y = [S.y(idx); S.y(idx)];
fprintf('Training the noise-augmented MLP on %d rows ...\n', size(X, 1));
model = train_models(X, y, cfg, 'mlp');

is_val = strcmp(S.split, 'val') & S.aug == 0;
[label, ~] = predict_features(S.X(is_val, :), model, cfg);
fprintf('Validation accuracy (clean val rows): %.4f\n', ...
    mean(strcmp(label, cellstr(S.y(is_val)))));

save(cfg.model_mlp_noiseaug_file, 'model');
fprintf('Saved %s\n', cfg.model_mlp_noiseaug_file);
end
