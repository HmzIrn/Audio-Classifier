function s03_train()
%S03_TRAIN  Train the SVM baseline and the MLP, then select on validation.
%
%   Runs src/train_models.m twice on the TRAIN split (clean + augmented
%   copies), compares validation accuracy (clean val rows only), and writes:
%     models/classifier.mat    the MLP used by the demo and the report
%     models/model_svm.mat     the SVM baseline
%     models/model_mlp.mat     the same MLP, kept for s04
%     results/tables/model_selection.csv
%
%   The assignment requires a neural network, so the MLP is always the saved
%   classifier. Validation accuracy is still reported for both models; the
%   SVM remains the baseline in model_svm.mat (see the DECISIONS.md Change
%   log). The test split is not touched here (DECISIONS.md section 4).

cfg = config();
rng(cfg.seed);
if ~isfile(cfg.features_mat)
    error('s03:noFeatures', ...
        'data/features.mat missing: run scripts/s02_extract_features.m first');
end
if ~isfolder(cfg.models_dir)
    mkdir(cfg.models_dir);       % tiny mode starts from an empty folder
end
if ~isfolder(cfg.tables_dir)
    mkdir(cfg.tables_dir);
end
S = load(cfg.features_mat);

is_train = strcmp(S.split, 'train');
is_val = strcmp(S.split, 'val') & S.aug == 0;
Xtrain = S.X(is_train, :);
ytrain = S.y(is_train);
Xval = S.X(is_val, :);
yval = S.y(is_val);

fprintf('Train rows: %d (clean %d, augmented %d)\n', ...
    size(Xtrain, 1), sum(is_train & S.aug == 0), sum(is_train & S.aug == 1));
fprintf('Validation rows (clean): %d\n\n', size(Xval, 1));

kinds = {'svm', 'mlp'};
val_accuracy = zeros(1, numel(kinds));
models = cell(1, numel(kinds));

for k = 1:numel(kinds)
    fprintf('Training %s ...\n', upper(kinds{k}));
    model = train_models(Xtrain, ytrain, cfg, kinds{k});
    [label, ~] = predict_features(Xval, model, cfg);
    val_accuracy(k) = mean(strcmp(label, cellstr(yval)));
    models{k} = model;
    save(fullfile(cfg.models_dir, sprintf('model_%s.mat', kinds{k})), 'model');
    fprintf('  %s validation accuracy: %.4f\n', upper(kinds{k}), val_accuracy(k));
end

% Save the MLP as the classifier even if the SVM wins on validation. The
% project brief requires a neural network; the two scores are within about
% 0.5 points. This is a requirement, not a claim that the MLP is better.
best = find(strcmp(kinds, 'mlp'), 1);
best_acc = val_accuracy(best);
chosen = models{best};
save(cfg.model_file, '-struct', 'chosen');
fprintf('\nSaved model: %s (validation accuracy %.4f)\n', ...
    upper(kinds{best}), best_acc);
fprintf('Saved %s\n', cfg.model_file);

selected = strcmp(kinds, kinds{best});
T = table(kinds.', val_accuracy.', selected.', ...
    'VariableNames', {'model', 'val_accuracy', 'selected'});
writetable(T, fullfile(cfg.tables_dir, 'model_selection.csv'));
end
