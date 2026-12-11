function plot_noiseaug_compare()
%PLOT_NOISEAUG_COMPARE  Accuracy versus SNR: clean model vs noise-augmented MLP.
%
%   Uses only saved files, so it runs in seconds:
%     results/tables/noise_robustness.csv          (clean model, band-pass on)
%     results/tables/noise_robustness_noiseaug.csv (noise-augmented model)
%     data/features.mat, models/classifier.mat, models/model_mlp_noiseaug.mat
%
%   One line per model: the mean over the 5 noise models at each SNR. The
%   dashed lines are the clean (no noise) test accuracies.
%
%   Writes results/figures/accuracy_vs_snr_noiseaug.png.

cfg = config();
S = load(cfg.features_mat);
is_test = strcmp(S.split, 'test') & S.aug == 0;
idx = find(is_test);
ytrue = cellstr(S.y(idx));

old = load(cfg.model_file);
new = load(cfg.model_mlp_noiseaug_file);
new = new.model;
[label_old, ~] = predict_features(S.X(idx, :), old, cfg);
[label_new, ~] = predict_features(S.X(idx, :), new, cfg);
acc_clean_old = mean(strcmp(label_old, ytrue));
acc_clean_new = mean(strcmp(label_new, ytrue));

Told = readtable(cfg.noise_robustness_csv);
Told = Told(Told.use_filter == 1, :);
Tnew = readtable(cfg.noise_robustness_noiseaug_csv);

snr = sort(unique(Tnew.snr_db));
mean_old = zeros(size(snr));
mean_new = zeros(size(snr));
std_old = zeros(size(snr));
std_new = zeros(size(snr));
for k = 1:numel(snr)
    mean_old(k) = mean(Told.accuracy(Told.snr_db == snr(k)));
    std_old(k) = std(Told.accuracy(Told.snr_db == snr(k)));
    mean_new(k) = mean(Tnew.accuracy(Tnew.snr_db == snr(k)));
    std_new(k) = std(Tnew.accuracy(Tnew.snr_db == snr(k)));
end

fig = figure('Visible', 'off', 'Color', 'w');
hold on;
h1 = errorbar(snr, mean_old, std_old, '-o', 'LineWidth', 1.5);
h2 = errorbar(snr, mean_new, std_new, '-s', 'LineWidth', 1.5);
xr = [min(snr) - 2, max(snr) + 2];
h3 = plot(xr, [acc_clean_old acc_clean_old], '--', 'LineWidth', 1);
h4 = plot(xr, [acc_clean_new acc_clean_new], '--', 'LineWidth', 1);
hold off;
grid on;
xlim(xr);
ylim([0, 1]);
xlabel('SNR (dB)');
ylabel('Accuracy (mean over 5 noise models)');
title('Band-pass on: clean model vs noise-augmented MLP');
legend([h1 h2 h3 h4], ...
    {'clean model', 'noise-augmented MLP', ...
     sprintf('clean model, no noise (%.3f)', acc_clean_old), ...
     sprintf('noise-augmented MLP, no noise (%.3f)', acc_clean_new)}, ...
    'Location', 'southeast');
set(gca, 'XTick', snr);
saveas(fig, cfg.noiseaug_figure);
close(fig);

fprintf('Clean model:            clean %.4f, -5 dB %.4f\n', ...
    acc_clean_old, mean_old(snr == -5));
fprintf('Noise-augmented model:  clean %.4f, -5 dB %.4f\n', ...
    acc_clean_new, mean_new(snr == -5));
fprintf('Figure written to %s\n', cfg.noiseaug_figure);
end
