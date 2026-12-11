function exp_clean_no_filter()
%EXP_CLEAN_NO_FILTER  Clean test accuracy with the band-pass filter OFF.
%
%   The saved MLP was trained on features that include the 80 Hz - 7 kHz
%   band-pass (cfg.use_filter = true). This extra check uses the SAME model,
%   no retraining and no noise, but recomputes the TEST features with the
%   band-pass switched off. It separates two effects in the report:
%     - a train/test mismatch (the model expects filtered features), and
%     - the effect of added noise (the noise robustness table).
%
%   The output copies results/tables/noise_robustness.csv and adds one row
%   with snr_db = Inf for this clean, filter-off measurement. Existing result
%   files are not changed.
%
%   Writes results/tables/noise_robustness_with_clean.csv.

cfg = config();
rng(cfg.seed);

if ~isfile(cfg.noise_robustness_csv)
    error('exp_clean_no_filter:noTable', ...
        '%s missing: run scripts/s05_noise_robustness.m first', cfg.noise_robustness_csv);
end
if ~isfile(cfg.model_file)
    error('exp_clean_no_filter:noModel', ...
        'models/classifier.mat missing: run scripts/s03_train.m first');
end

S = load(cfg.features_mat);
model = load(cfg.model_file);
is_test = strcmp(S.split, 'test') & S.aug == 0;
idx = find(is_test);
ytrue = cellstr(S.y(idx));

fprintf('Recomputing %d clean test features with the band-pass OFF ...\n', numel(idx));
cfg_off = cfg;
cfg_off.use_filter = false;
X = zeros(numel(idx), cfg.N_FEATURES);
for k = 1:numel(idx)
    x = load_audio(fullfile(cfg.root, S.filepath{idx(k)}), cfg);
    X(k, :) = extract_features(x, cfg_off);
end
[label, ~] = predict_features(X, model, cfg_off);
acc_off = mean(strcmp(label, ytrue));

fprintf('Clean accuracy, filter ON  (saved features): %.4f\n', ...
    clean_accuracy(S, idx, model, cfg));
fprintf('Clean accuracy, filter OFF (recomputed):     %.4f\n', acc_off);

% Start from the existing 50-row table, then append the clean filter-off row.
T = readtable(cfg.noise_robustness_csv);
clean_row = table({'clean_no_filter'}, NaN, Inf, 0, acc_off, ...
    'VariableNames', T.Properties.VariableNames);
T = [T; clean_row];
writetable(T, cfg.noise_robustness_clean_csv);
fprintf('Table written to %s (%d rows)\n', cfg.noise_robustness_clean_csv, height(T));
end

% -------------------------------------------------------------------------
function acc = clean_accuracy(S, idx, model, cfg)
%CLEAN_ACCURACY  Reference from the features already saved in features.mat.
[label, ~] = predict_features(S.X(idx, :), model, cfg);
acc = mean(strcmp(label, cellstr(S.y(idx))));
end
