function exp_ablation()
%EXP_ABLATION  Validation accuracy with and without the pitch and MFCC blocks.
%
%   Trains the same model type four times on the train split and scores the
%   clean validation split. The test split is never used here. Writes
%   results/tables/ablation.csv.
%
%   Feature blocks (DECISIONS.md section 2):
%     1-52   MFCC + delta-MFCC
%     53-60  ZCR, RMS, energy, centroid
%     61-63  pitch

cfg = config();
rng(cfg.seed);
S = load(cfg.features_mat);

is_train = strcmp(S.split, 'train');
is_val = strcmp(S.split, 'val') & S.aug == 0;
Xtrain = S.X(is_train, :);
ytrain = S.y(is_train);
Xval = S.X(is_val, :);
yval = S.y(is_val);

% Use the same model family that was selected on validation in s03.
if isfile(cfg.model_file)
    L = load(cfg.model_file);
    kind = L.kind;
else
    kind = 'mlp';
end

names = {'all', 'no_pitch', 'no_mfcc', 'no_mfcc_no_pitch'};
idx = {1:63, 1:60, 53:63, 53:60};
accuracy = zeros(1, numel(names));

for k = 1:numel(names)
    model = train_models(Xtrain(:, idx{k}), ytrain, cfg, kind);
    [label, ~] = predict_features(Xval(:, idx{k}), model, cfg);
    accuracy(k) = mean(strcmp(label, cellstr(yval)));
    fprintf('%-18s (%2d features): validation accuracy %.4f\n', ...
        names{k}, numel(idx{k}), accuracy(k));
end

T = table(names.', accuracy.', ...
    'VariableNames', {'subset', 'val_accuracy'});
writetable(T, fullfile(cfg.tables_dir, 'ablation.csv'));
fprintf('Ablation written to results/tables/ablation.csv (model: %s)\n', kind);
end
