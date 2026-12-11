function exp_bandlimit()
%EXP_BANDLIMIT  Does the classifier rely on recording bandwidth?
%
%   The three datasets were recorded with different equipment and bandwidth
%   (telephone-like speech, CD-like music, varied UrbanSound8K clips). A
%   classifier can learn "how wide the spectrum is" instead of "what the
%   sound is". This experiment keeps the classifier fixed (no retraining) and
%   low-pass filters every TEST clip at 4 kHz, so all clips share a narrow
%   band. If accuracy stays high, the classifier does not depend on the very
%   high frequencies. If it drops a lot, bandwidth was doing much of the work.
%
%   Writes results/tables/bandlimit_4k.csv with the clean and 4 kHz accuracy.

cfg = config();
rng(cfg.seed);

S = load(cfg.features_mat);
model = load(cfg.model_file);
is_test = strcmp(S.split, 'test') & S.aug == 0;
idx = find(is_test);

% Clean reference: the features already in features.mat.
[label_clean, ~] = predict_features(S.X(idx, :), model, cfg);
acc_clean = mean(strcmp(label_clean, cellstr(S.y(idx))));

fprintf('Band-limiting %d test clips to 4 kHz ...\n', numel(idx));
X = zeros(numel(idx), cfg.N_FEATURES);
for k = 1:numel(idx)
    x = load_audio(fullfile(cfg.root, S.filepath{idx(k)}), cfg);
    X(k, :) = extract_features(lowpass_4k(x, cfg), cfg);
end
[label_band, ~] = predict_features(X, model, cfg);
acc_band = mean(strcmp(label_band, cellstr(S.y(idx))));

T = table({'clean'; 'bandlimited_4k'}, [acc_clean; acc_band], ...
    'VariableNames', {'condition', 'accuracy'});
out = fullfile(cfg.tables_dir, 'bandlimit_4k.csv');
writetable(T, out);

fprintf('Clean accuracy:           %.4f\n', acc_clean);
fprintf('4 kHz band-limited:       %.4f\n', acc_band);
fprintf('Change:                   %+.4f\n', acc_band - acc_clean);
fprintf('Table written to %s\n', out);
end

% -------------------------------------------------------------------------
function y = lowpass_4k(x, cfg)
%LOWPASS_4K  Butterworth low-pass at 4 kHz, zero-phase, padded (same style as
%apply_bandpass.m). This is an extra experiment, not part of the pipeline.
x = x(:);
[b, a] = butter(8, 4000 / (cfg.fs / 2), 'low');
[sos, g] = tf2sos(b, a);

pad = min(cfg.fs, numel(x));
xp = [flipud(x(1:pad)); x; flipud(x(end - pad + 1:end))];
y = sosfilt(sos, xp) * g;
y = flipud(sosfilt(sos, flipud(y))) * g;
y = y(pad + 1:pad + numel(x));
end
