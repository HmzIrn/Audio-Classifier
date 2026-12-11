function [label, conf] = predict_clip(x, modelStruct, cfg)
%PREDICT_CLIP  Classify one audio clip and report a confidence.
%
%   [label, conf] = predict_clip(x, modelStruct, cfg)
%
%   x is the same kind of clip the pipeline uses (any length is fine; the
%   feature step normalizes it). The features come from extract_features, the
%   ONLY place they are computed, so the demo and the batch evaluation cannot
%   drift apart. Standardization uses mu and sigma stored inside the model.
%
%   label  one of modelStruct.classes (char)
%   conf   largest score, clipped to [0, 1]

if nargin < 3 || isempty(cfg)
    cfg = config();
end
f = extract_features(x, cfg);
[labels, conf] = predict_features(f, modelStruct, cfg);
label = labels{1};
conf = conf(1);
end
