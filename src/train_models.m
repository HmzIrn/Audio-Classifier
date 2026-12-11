% TRAIN_MODELS  Train the baseline SVM and the main neural network.
%
% Decisions (DECISIONS.md section 4): baseline fitcecoc with RBF templates,
% main model fitcnet with LayerSizes cfg.mlp_layers; standardize inputs with
% mean and std computed on TRAIN ROWS ONLY and store them in the model struct.
% Saved fields: mdl, mu, sigma, classes, config_snapshot, version.
%
% Sprint 2 task. TODO sprint2: implement.
