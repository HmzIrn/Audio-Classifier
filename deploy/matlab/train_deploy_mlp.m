function model = train_deploy_mlp(X, y, cfg, Xval, yval)
%TRAIN_DEPLOY_MLP  The [64 32] patternnet that gets exported to C.
%
%   model = train_deploy_mlp(X, y, cfg)
%   model = train_deploy_mlp(X, y, cfg, Xval, yval)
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
%     trainscg, crossentropy, cfg.mlp_epochs, no input/output processing.
%
%   The deployment data is heavily augmented (domain + noise copies), so
%   trainscg uses cfg.mlp_l2_lambda and, when Xval/yval are supplied, the
%   clean validation split for early stopping (patience cfg.mlp_max_fail).
%   The validation rows are appended to the network inputs but excluded from
%   the training indices, so they never contribute to the gradient and
%   standardization (mu, sigma) still uses TRAIN rows only.

if ~iscategorical(y)
    y = categorical(y, cfg.classes);
end

mu = mean(X, 1);
sigma = std(X, 0, 1);
sigma(sigma == 0) = 1;                 % constant feature: no scaling
Z = (X - mu) ./ sigma;

T = zeros(numel(cfg.classes), size(Z, 1));
for c = 1:numel(cfg.classes)
    T(c, strcmp(cellstr(y), cfg.classes{c})) = 1;
end

rng(cfg.seed);
net = patternnet(cfg.mlp_layers);
net.trainFcn = 'trainscg';
net.performFcn = 'crossentropy';
net.trainParam.epochs = cfg.mlp_epochs;
net.trainParam.lambda = cfg.mlp_l2_lambda;
net.trainParam.showWindow = false;
net.trainParam.showCommandLine = false;
net.inputs{1}.processFcns = {};

if nargin >= 5 && ~isempty(Xval)
    if ~iscategorical(yval)
        yval = categorical(yval, cfg.classes);
    end
    Zval = (Xval - mu) ./ sigma;
    Tval = zeros(numel(cfg.classes), size(Zval, 1));
    for c = 1:numel(cfg.classes)
        Tval(c, strcmp(cellstr(yval), cfg.classes{c})) = 1;
    end
    n_train = size(Z, 1);
    n_val = size(Zval, 1);
    Z_all = [Z; Zval];
    T_all = [T, Tval];
    net.divideFcn = 'divideind';
    net.divideParam.trainInd = 1:n_train;
    net.divideParam.valInd = n_train + (1:n_val);
    net.divideParam.testInd = [];
    net.trainParam.max_fail = cfg.mlp_max_fail;
    net = train(net, Z_all.', T_all);
else
    net.divideFcn = 'dividetrain';
    net = train(net, Z.', T);
end

model.mdl = net;
model.model_type = 'mlp_patternnet';
model.mu = mu;
model.sigma = sigma;
model.classes = cfg.classes;
model.config_snapshot = cfg;
model.version = cfg.model_version;
model.kind = 'mlp';
end
