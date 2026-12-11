function s04_evaluate()
%S04_EVALUATE  Clean test metrics for both models and the saved classifier.
%
%   Uses the TEST split (clean rows only) once, at the end of the project.
%   Writes:
%     results/tables/clean_metrics.csv
%     results/tables/confusion_svm.csv, confusion_mlp.csv
%     results/figures/confusion_svm.png, confusion_mlp.png
%
%   The hard gate is cfg.accuracy_gate; cfg.accuracy_target is the goal.

cfg = config();
rng(cfg.seed);
if ~isfolder(cfg.figures_dir)
    mkdir(cfg.figures_dir);
end
if ~isfolder(cfg.tables_dir)
    mkdir(cfg.tables_dir);
end
S = load(cfg.features_mat);
is_test = strcmp(S.split, 'test') & S.aug == 0;
Xtest = S.X(is_test, :);
ytest = S.y(is_test);

names = {'svm', 'mlp'};
rows = table();
for k = 1:numel(names)
    file = fullfile(cfg.models_dir, sprintf('model_%s.mat', names{k}));
    if ~isfile(file)
        error('s04:noModel', 'Missing %s: run scripts/s03_train.m first.', file);
    end
    L = load(file);
    model = L.model;
    [label, ~] = predict_features(Xtest, model, cfg);
    m = metrics(ytest, label, cfg.classes);

    fprintf('\n%s clean test accuracy: %.4f\n', upper(names{k}), m.accuracy);
    disp(array2table(m.confusion, 'RowNames', cfg.classes, ...
        'VariableNames', cfg.classes));

    writetable(array2table(m.confusion, 'VariableNames', cfg.classes), ...
        fullfile(cfg.tables_dir, sprintf('confusion_%s.csv', names{k})));
    plot_confusion(m.confusion, cfg.classes, upper(names{k}), ...
        fullfile(cfg.figures_dir, sprintf('confusion_%s.png', names{k})));

    for c = 1:numel(cfg.classes)
        rows = [rows; table({names{k}}, {cfg.classes{c}}, m.accuracy, ...
            m.precision(c), m.recall(c), m.f1(c), ...
            'VariableNames', {'model', 'class', 'accuracy', ...
            'precision', 'recall', 'f1'})]; %#ok<AGROW>
    end
    rows = [rows; table({names{k}}, {'overall'}, m.accuracy, ...
        m.macro_precision, m.macro_recall, m.macro_f1, ...
        'VariableNames', {'model', 'class', 'accuracy', ...
        'precision', 'recall', 'f1'})]; %#ok<AGROW>
end

writetable(rows, cfg.clean_metrics_csv);
fprintf('\nMetrics written to %s\n', cfg.clean_metrics_csv);

best = max(rows.accuracy);
if best < cfg.accuracy_gate
    warning('s04:gate', ...
        'Clean test accuracy %.4f is below the hard gate %.2f. Write a diagnosis in the DECISIONS.md Change log before continuing.', ...
        best, cfg.accuracy_gate);
elseif best >= cfg.accuracy_target
    fprintf('Hard gate %.2f met; target %.2f met.\n', ...
        cfg.accuracy_gate, cfg.accuracy_target);
else
    fprintf('Hard gate %.2f met; target %.2f NOT met.\n', ...
        cfg.accuracy_gate, cfg.accuracy_target);
end
end

% -------------------------------------------------------------------------
function plot_confusion(C, classes, title_text, out_file)
%PLOT_CONFUSION  Draw the matrix with imagesc (no extra toolbox needed).
fig = figure('Visible', 'off', 'Color', 'w');
imagesc(C);
colormap(flipud(gray));
colorbar;
axis square;
set(gca, 'XTick', 1:numel(classes), 'XTickLabel', classes, ...
    'YTick', 1:numel(classes), 'YTickLabel', classes, 'TickLabelInterpreter', 'none');
xlabel('Predicted class');
ylabel('True class');
title(sprintf('%s — clean test confusion matrix', title_text));
total = sum(C(:));
for r = 1:size(C, 1)
    for c = 1:size(C, 2)
        if total > 0
            share = C(r, c) / total;
        else
            share = 0;
        end
        text(c, r, sprintf('%d\n(%.1f%%)', C(r, c), 100 * share), ...
            'HorizontalAlignment', 'center', 'FontSize', 10);
    end
end
saveas(fig, out_file);
close(fig);
end
