function s05_noise_robustness()
%S05_NOISE_ROBUSTNESS  Accuracy versus SNR for every noise model.
%
%   Test split only. The noise is added to the clip BEFORE the features are
%   computed again, so the classifier sees the noisy audio, not noisy feature
%   values (DECISIONS.md section 2). Conditions: cfg.snr_db_list, the noise
%   models in section 5, Nakagami m values, and the band-pass on and off.
%
%   Writes:
%     results/tables/noise_robustness.csv
%     results/figures/accuracy_vs_snr.png
%
%   Noise uses the seeded random generator, so a rerun gives the same table.
%   With 405 test clips and 50 conditions the run takes about 20 minutes.

cfg = config();
rng(cfg.seed);
if ~isfolder(cfg.figures_dir)
    mkdir(cfg.figures_dir);
end
if ~isfolder(cfg.tables_dir)
    mkdir(cfg.tables_dir);
end

if ~isfile(cfg.features_mat)
    error('s05:noFeatures', ...
        'data/features.mat missing: run scripts/s02_extract_features.m first');
end
if ~isfile(cfg.model_file)
    error('s05:noModel', ...
        'models/classifier.mat missing: run scripts/s03_train.m first');
end

S = load(cfg.features_mat);
is_test = strcmp(S.split, 'test') & S.aug == 0;
idx = find(is_test);
ytrue = cellstr(S.y(idx));
Xclean = S.X(idx, :);

fprintf('Loading %d clean test clips ...\n', numel(idx));
clips = cell(numel(idx), 1);
for k = 1:numel(idx)
    clips{k} = load_audio(fullfile(cfg.root, S.filepath{idx(k)}), cfg);
end

model = load(cfg.model_file);
fprintf('Evaluating noise conditions (this may take a few minutes) ...\n');
[T, clean_accuracy] = evaluate_noise_robustness(clips, ytrue, Xclean, model, cfg);

writetable(T, cfg.noise_robustness_csv);
fprintf('Noise-free accuracy (saved model): %.4f\n', clean_accuracy);
fprintf('Noise robustness table written to %s\n', cfg.noise_robustness_csv);

plot_results(T, cfg, clean_accuracy);

% Point out every condition that falls below the hard gate.
below = T(T.accuracy < cfg.accuracy_gate, :);
if isempty(below)
    fprintf('No condition fell below the hard gate %.2f.\n', cfg.accuracy_gate);
else
    fprintf('%d condition(s) fell below the hard gate %.2f:\n', ...
        height(below), cfg.accuracy_gate);
    fprintf('  %-9s %5s %7s %5s %8s\n', 'model', 'm', 'snr', 'filt', 'acc');
    for k = 1:height(below)
        fprintf('  %-9s %5g %7g %5d %8.4f\n', below.model{k}, below.m(k), ...
            below.snr_db(k), below.use_filter(k), below.accuracy(k));
    end
end
end

% -------------------------------------------------------------------------
function plot_results(T, cfg, clean_accuracy)
%One panel for filter off and one for filter on; one line per noise model.
fig = figure('Visible', 'off', 'Color', 'w');
flags = [0, 1];
for p = 1:2
    subplot(1, 2, p);
    hold on;
    labels = {};
    rows = T.use_filter == flags(p);
    conditions = {'gaussian', NaN; 'rayleigh', NaN};
    for m0 = cfg.nakagami_m
        conditions(end + 1, :) = {'nakagami', m0}; %#ok<AGROW>
    end
    for c = 1:size(conditions, 1)
        name = conditions{c, 1};
        m = conditions{c, 2};
        pick = rows & strcmp(T.model, name) & ...
            ((isnan(m) & isnan(T.m)) | (T.m == m));
        sub = T(pick, :);
        [snr, order] = sort(sub.snr_db, 'descend');
        plot(snr, sub.accuracy(order), '-o', 'LineWidth', 1.5);
        if isnan(m)
            labels{end + 1} = name; %#ok<AGROW>
        else
            labels{end + 1} = sprintf('%s m=%g', name, m); %#ok<AGROW>
        end
    end
    hold off;
    grid on;
    xlim([min(cfg.snr_db_list) - 2, max(cfg.snr_db_list) + 2]);
    ylim([0, 1]);
    xlabel('SNR (dB)');
    ylabel('Accuracy');
    if flags(p), state = 'filter on'; else, state = 'filter off'; end
    title(sprintf('Band-pass %s (clean %.3f)', state, clean_accuracy));
    legend(labels, 'Location', 'southwest');
    set(gca, 'XTick', sort(cfg.snr_db_list));
end
saveas(fig, fullfile(cfg.figures_dir, 'accuracy_vs_snr.png'));
close(fig);
end
