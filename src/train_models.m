function model = train_models(X, y, cfg, kind)
%TRAIN_MODELS  Train a classifier on the training rows.
%
%   model = train_models(X, y, cfg, kind)
%
%   kind = 'svm'  baseline: multiclass SVM with an RBF kernel. We use
%                 fitcecoc when the Statistics and Machine Learning Toolbox is
%                 installed (DECISIONS.md section 4). Otherwise we train the
%                 same idea as a kernel least-squares SVM, which only needs a
%                 linear solve.
%   kind = 'mlp'  main model: two hidden layers [64 32] with ReLU. We use
%                 fitcnet when it is available, else patternnet from the Deep
%                 Learning Toolbox (the documented fallback).
%
%   Standardization uses the mean and standard deviation of the rows passed
%   in. The caller passes TRAIN rows only, so validation and test information
%   never leaks into mu and sigma. Both are stored in the returned struct.
%
%   model fields (DECISIONS.md section 4): mdl, mu, sigma, classes,
%   config_snapshot, version. Extra fields (model_type, kind) let predict
%   dispatch to the right scoring code.

if nargin < 4 || isempty(kind)
    kind = 'mlp';
end
if ~iscategorical(y)
    y = categorical(y, cfg.classes);
end

mu = mean(X, 1);
sigma = std(X, 0, 1);
sigma(sigma == 0) = 1;                     % constant feature: no scaling
Z = (X - mu) ./ sigma;

switch lower(kind)
    case 'svm'
        if ~isempty(which('fitcecoc'))
            t = templateSVM('KernelFunction', cfg.svm_kernel, ...
                'Standardize', false);
            mdl = fitcecoc(Z, y, 'Learners', t, 'Coding', 'onevsone');
            model_type = 'svm_ecoc';
        else
            mdl = train_lssvm(Z, y, cfg);
            model_type = 'svm_lssvm';
        end
    case 'mlp'
        if ~isempty(which('fitcnet'))
            rng(cfg.seed);
            mdl = fitcnet(Z, y, 'LayerSizes', cfg.mlp_layers, ...
                'Activations', 'relu', 'Standardize', false, ...
                'IterationLimit', cfg.mlp_epochs, 'Verbose', 0);
            model_type = 'mlp_fitcnet';
        elseif ~isempty(which('patternnet'))
            mdl = train_patternnet(Z, y, cfg);
            model_type = 'mlp_patternnet';
        else
            error('train_models:noMLP', ...
                'Neither fitcnet nor patternnet is available. Install the Statistics and Machine Learning Toolbox or the Deep Learning Toolbox.');
        end
    otherwise
        error('train_models:badKind', 'kind must be ''svm'' or ''mlp''.');
end

model.mdl = mdl;
model.model_type = model_type;
model.mu = mu;
model.sigma = sigma;
model.classes = cfg.classes;
model.config_snapshot = cfg;
model.version = cfg.model_version;
model.kind = lower(kind);
end

% -------------------------------------------------------------------------
function mdl = train_lssvm(Z, y, cfg)
%TRAIN_LSSVM  Kernel least-squares SVM, one classifier per class.
% For each class we solve (K + lambda*I) * alpha = target, where target is +1
% for that class and -1 for the others, and K is the RBF kernel matrix
% K(i,j) = exp(-gamma * ||z_i - z_j||^2). This is ridge regression in the
% kernel space, so one linear solve gives the decision function.
n = size(Z, 1);
D2 = squared_distance(Z, Z);
scale = median(D2(:));
if scale <= 0
    scale = 1;
end
mdl.gamma = 1 / scale;

K = exp(-mdl.gamma * D2);
Y = -ones(n, numel(cfg.classes));
for c = 1:numel(cfg.classes)
    Y(strcmp(cellstr(y), cfg.classes{c}), c) = 1;
end
A = K + cfg.lssvm_lambda * eye(n);
R = chol(A);
mdl.alpha = R \ (R' \ Y);
mdl.support = Z;
end

% -------------------------------------------------------------------------
function net = train_patternnet(Z, y, cfg)
%TRAIN_PATTERNNET  Two-layer network from the Deep Learning Toolbox.
% patternnet already ends in a softmax layer and uses tansig hidden layers.
% We keep tansig here: with poslin and trainscg the network stalled at about
% 0.68 validation accuracy, while tansig reached 0.97 (see the DECISIONS.md
% Change log). We do our own train/validation split, so all rows are used.
rng(cfg.seed);
net = patternnet(cfg.mlp_layers);
net.divideFcn = 'dividetrain';
net.trainFcn = 'trainscg';
net.performFcn = 'crossentropy';
net.trainParam.epochs = cfg.mlp_epochs;
net.trainParam.showWindow = false;
net.trainParam.showCommandLine = false;
net.inputs{1}.processFcns = {};
net.outputs{2}.processFcns = {};

T = zeros(numel(cfg.classes), size(Z, 1));
for c = 1:numel(cfg.classes)
    T(c, strcmp(cellstr(y), cfg.classes{c})) = 1;
end
net = train(net, Z.', T);
end

% -------------------------------------------------------------------------
function D2 = squared_distance(A, B)
%SQUARED_DISTANCE  Pairwise squared Euclidean distance without pdist2.
D2 = sum(A .^ 2, 2) + sum(B .^ 2, 2)' - 2 * (A * B.');
D2(D2 < 0) = 0;                            % remove tiny negative round-off
end
