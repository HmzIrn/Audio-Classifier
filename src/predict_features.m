function [labels, conf] = predict_features(X, modelStruct, cfg)
%PREDICT_FEATURES  Classify feature rows with a trained model struct.
%
%   [labels, conf] = predict_features(X, modelStruct, cfg)
%
%   X is n x 63. The model's own mu and sigma standardize the rows, so the
%   same scaling as training is used. labels is an n x 1 cellstr from the
%   model's class order, conf is the largest score clipped to [0, 1].
%
%   This is the single prediction path: predict_clip extracts features and
%   then calls this function, and the evaluation scripts call it directly.

if nargin < 3 || isempty(cfg)
    cfg = config();
end
classes = modelStruct.classes;
Z = (X - modelStruct.mu) ./ modelStruct.sigma;
n = size(Z, 1);
idx = ones(n, 1);
conf = ones(n, 1);

switch modelStruct.model_type
    case 'svm_lssvm'
        mdl = modelStruct.mdl;
        K = exp(-mdl.gamma * squared_distance(Z, mdl.support));
        scores = K * mdl.alpha;
        P = softmax_rows(scores);
        [conf, idx] = max(P, [], 2);

    case 'svm_ecoc'
        [lab, score] = predict(modelStruct.mdl, Z);
        lab = cellstr(lab);
        for k = 1:n
            idx(k) = find(strcmp(classes, lab{k}), 1);
        end
        if isempty(score)
            conf = ones(n, 1);
        else
            P = softmax_rows(double(score));
            conf = max(P, [], 2);
        end

    case 'mlp_patternnet'
        P = modelStruct.mdl(Z.');          % 3 x n posterior
        P = double(P).';
        [conf, idx] = max(P, [], 2);

    case 'mlp_fitcnet'
        [lab, score] = predict(modelStruct.mdl, Z);
        lab = cellstr(lab);
        for k = 1:n
            idx(k) = find(strcmp(classes, lab{k}), 1);
        end
        conf = max(double(score), [], 2);

    otherwise
        error('predict_features:badType', ...
            'Unknown model_type "%s".', modelStruct.model_type);
end

labels = reshape(classes(idx), [], 1);
conf = min(max(conf, 0), 1);
end

% -------------------------------------------------------------------------
function P = softmax_rows(S)
%SOFTMAX_ROWS  Turn arbitrary scores into values in [0, 1] that sum to 1.
S = S - max(S, [], 2);
E = exp(S);
P = E ./ sum(E, 2);
end

% -------------------------------------------------------------------------
function D2 = squared_distance(A, B)
%SQUARED_DISTANCE  Pairwise squared Euclidean distance without pdist2.
D2 = sum(A .^ 2, 2) + sum(B .^ 2, 2)' - 2 * (A * B.');
D2(D2 < 0) = 0;
end
