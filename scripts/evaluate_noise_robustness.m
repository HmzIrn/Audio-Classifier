function [T, clean_accuracy] = evaluate_noise_robustness(clips, ytrue, Xclean, model, cfg)
%EVALUATE_NOISE_ROBUSTNESS  Accuracy versus SNR for every noise condition.
%
%   [T, clean_accuracy] = evaluate_noise_robustness(clips, ytrue, Xclean, model, cfg)
%
%   clips       1 x n cell of clean clip signals (same order as ytrue)
%   ytrue       1 x n cellstr of true labels
%   Xclean      n x 63 clean features from the batch pipeline (s02) for the
%               same clips. Used only for the noise-free reference accuracy.
%   model       saved model struct (mdl, mu, sigma, classes, model_type)
%
%   The noisy features are always recomputed: we add the noise to the clip,
%   then call extract_features, exactly as the fixed pipeline says
%   (DECISIONS.md section 2). For the filter on/off comparison the features
%   are recomputed again with cfg.use_filter changed.
%
%   T has one row per (noise condition, SNR, filter state) with columns
%   model, m, snr_db, use_filter, accuracy.

cfg0 = cfg;
conditions = conditions_list(cfg0);
n_rows = numel(cfg0.snr_db_list) * size(conditions, 1) * 2;
T = table(cell(n_rows, 1), zeros(n_rows, 1), zeros(n_rows, 1), ...
    zeros(n_rows, 1), zeros(n_rows, 1), ...
    'VariableNames', {'model', 'm', 'snr_db', 'use_filter', 'accuracy'});

% Noise-free reference from the batch features (same order as clips).
[label_clean, ~] = predict_features(Xclean, model, cfg0);
clean_accuracy = mean(strcmp(label_clean, ytrue));

row = 0;
for flag = [0, 1]
    cfg_f = cfg0;
    cfg_f.use_filter = logical(flag);
    for c = 1:size(conditions, 1)
        for snr = cfg0.snr_db_list
            X = zeros(numel(clips), cfg0.N_FEATURES);
            for i = 1:numel(clips)
                y = add_noise(clips{i}, snr, conditions{c, 1}, ...
                    conditions{c, 2}, cfg0);
                X(i, :) = extract_features(y, cfg_f);
            end
            [label, ~] = predict_features(X, model, cfg_f);
            row = row + 1;
            T.model{row} = conditions{c, 1};
            T.m(row) = conditions{c, 2};
            T.snr_db(row) = snr;
            T.use_filter(row) = flag;
            T.accuracy(row) = mean(strcmp(label, ytrue));
        end
    end
end
end

% -------------------------------------------------------------------------
function conditions = conditions_list(cfg)
%One row per (model, m). Gaussian and Rayleigh ignore m (NaN placeholder).
conditions = {};
for k = 1:numel(cfg.noise_models)
    name = cfg.noise_models{k};
    if strcmp(name, 'nakagami')
        for m = cfg.nakagami_m
            conditions(end + 1, :) = {name, m}; %#ok<AGROW>
        end
    else
        conditions(end + 1, :) = {name, NaN}; %#ok<AGROW>
    end
end
end
