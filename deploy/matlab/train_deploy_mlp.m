function model = train_deploy_mlp(X, y, cfg)
%TRAIN_DEPLOY_MLP  The [64 32] patternnet that gets exported to C.
%
%   model = train_deploy_mlp(X, y, cfg)
%
%   src/train_models.m prefers fitcnet when it is present, but the deployment
%   needs the network object that exposes net.IW, net.LW and net.b (the
%   weights exported to model_weights.h) and tansig hidden layers, which the
%   firmware calls tanhf for. fitcnet is a ClassificationNeuralNetwork object
%   with ReLU activations and no such fields, so the deployment trains
%   patternnet directly with the same settings as the documented fallback in
%   src/train_models.m:
%
%     patternnet([64 32]), tansig hidden layers, softmax output,
%     trainscg, crossentropy, 1000 epochs, no input/output processing,
%     all rows used (divideFcn = 'dividetrain': the split is decided here).
%
%   Standardization (mu, sigma) is computed on the rows passed in, which are
%   TRAIN rows only, and stored in the struct exactly like train_models does.

if ~iscategorical(y)
    y = categorical(y, cfg.classes);
end

mu = mean(X, 1);
sigma = std(X, 0, 1);
sigma(sigma == 0) = 1;                 % constant feature: no scaling
Z = (X - mu) ./ sigma;

rng(cfg.seed);
net = patternnet(cfg.mlp_layers);
net.divideFcn = 'dividetrain';
net.trainFcn = 'trainscg';
net.performFcn = 'crossentropy';
net.trainParam.epochs = cfg.mlp_epochs;
net.trainParam.showWindow = false;
net.trainParam.showCommandLine = false;
net.inputs{1}.processFcns = {};

T = zeros(numel(cfg.classes), size(Z, 1));
for c = 1:numel(cfg.classes)
    T(c, strcmp(cellstr(y), cfg.classes{c})) = 1;
end
net = train(net, Z.', T);

model.mdl = net;
model.model_type = 'mlp_patternnet';
model.mu = mu;
model.sigma = sigma;
model.classes = cfg.classes;
model.config_snapshot = cfg;
model.version = cfg.model_version;
model.kind = 'mlp';
end
