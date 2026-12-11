% PREDICT_CLIP  Classify one normalized clip and report confidence.
%
% Planned interface (DECISIONS.md section 6):
%   [label, conf] = predict_clip(x, modelStruct, cfg)
%
% Calls extract_features (never a private copy of it), standardizes with the
% mu/sigma stored in the model, and returns a label from cfg.classes and a
% confidence clipped to [0, 1].
%
% Sprint 2 task. TODO sprint2: implement.
