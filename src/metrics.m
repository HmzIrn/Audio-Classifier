function m = metrics(a, b, classes)
%METRICS  Accuracy, confusion matrix and per-class precision, recall and F1.
%
%   m = metrics(C)                  from a hand-built confusion matrix
%   m = metrics(yTrue, yPred, classes)
%
%   Rows of C are true classes, columns are predicted classes, in the fixed
%   order speech / music / noise. The function is small and works from the
%   confusion matrix so a unit test can check it by hand.
%
%   m.accuracy    trace(C) / sum(C)
%   m.precision   diag(C) / column sums  (of the predicted labels)
%   m.recall      diag(C) / row sums     (of the true labels)
%   m.f1          2*P*R / (P+R), 0 when P+R is 0

if nargin < 3 || isempty(classes)
    classes = {'speech', 'music', 'noise'};
end

if nargin == 1
    C = double(a);
else
    true_idx = label_index(a, classes);
    pred_idx = label_index(b, classes);
    C = zeros(numel(classes));
    for k = 1:numel(true_idx)
        C(true_idx(k), pred_idx(k)) = C(true_idx(k), pred_idx(k)) + 1;
    end
end

total = sum(C(:));
if total == 0
    accuracy = 0;
else
    accuracy = trace(C) / total;
end

precision = zeros(numel(classes), 1);
recall = zeros(numel(classes), 1);
f1 = zeros(numel(classes), 1);
for c = 1:numel(classes)
    tp = C(c, c);
    if sum(C(:, c)) > 0
        precision(c) = tp / sum(C(:, c));
    end
    if sum(C(c, :)) > 0
        recall(c) = tp / sum(C(c, :));
    end
    if precision(c) + recall(c) > 0
        f1(c) = 2 * precision(c) * recall(c) / (precision(c) + recall(c));
    end
end

m.accuracy = accuracy;
m.confusion = C;
m.classes = classes;
m.precision = precision;
m.recall = recall;
m.f1 = f1;
if isempty(precision)
    m.macro_precision = 0;
    m.macro_recall = 0;
    m.macro_f1 = 0;
else
    m.macro_precision = mean(precision);
    m.macro_recall = mean(recall);
    m.macro_f1 = mean(f1);
end
end

% -------------------------------------------------------------------------
function idx = label_index(v, classes)
%LABEL_INDEX  Map labels (categorical, string or cell) to class numbers.
if iscategorical(v)
    v = cellstr(v);
elseif isstring(v)
    v = cellstr(v);
end
idx = zeros(numel(v), 1);
for k = 1:numel(v)
    hit = find(strcmp(classes, v{k}), 1);
    if isempty(hit)
        error('metrics:badLabel', 'Label "%s" is not in the class list.', v{k});
    end
    idx(k) = hit;
end
end
