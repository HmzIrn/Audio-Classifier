function export_az3166_headers(model, cfg, test_acc, val_acc, n_train)
%EXPORT_AZ3166_HEADERS  Write the float32 C headers for the AZ3166 firmware.
%
%   export_az3166_headers(model, cfg, test_acc, val_acc, n_train)
%
%   model    struct from src/train_models.m, kind = 'mlp' (patternnet,
%            tansig hidden layers, softmax output)
%   cfg      az3166_cfg()
%   test_acc, val_acc, n_train  numbers copied into the header comment
%
%   Writes
%     deploy/az3166/include/model_weights.h   mu, inv_sigma, W1..W3, b1..b3
%     deploy/az3166/include/dsp_tables.h      SOS sections, gain, Hamming
%                                             window, sparse mel filterbank,
%                                             DCT-II matrix, cfg constants
%
%   The forward pass the headers describe is
%     z  = (x - mu) .* inv_sigma
%     a1 = tanh(W1*z + b1)          64 values
%     a2 = tanh(W2*a1 + b2)         32 values
%     p  = softmax(W3*a2 + b3)      3 values, order speech/music/noise
%   which is what src/predict_features.m computes for a patternnet, apart
%   from the float32 rounding. The function checks that numerically before it
%   writes anything.

net = model.mdl;
W1 = net.IW{1, 1};
b1 = net.b{1};
W2 = net.LW{2, 1};
b2 = net.b{2};
W3 = net.LW{3, 2};
b3 = net.b{3};

mu = model.mu(:);
inv_sigma = 1 ./ model.sigma(:);

if size(W1, 2) ~= cfg.N_FEATURES || size(W3, 1) ~= numel(cfg.classes)
    error('export_az3166_headers:shape', 'Unexpected network shape.');
end

% Self-check 1: the manual forward pass matches the trained network.
% The check runs in standardized space (z ~ N(0,1)), the range the network
% actually sees. Raw random features would sit far outside the training range
% and saturate every tanh, which makes the comparison meaningless.
rng(cfg.seed);
Z = randn(8, cfg.N_FEATURES);              % 8 x 63, rows are clips
P_net = double(net(Z.')).';
P_man = softmax_cols(W3 * tanh(W2 * tanh(W1 * Z.' + b1) + b2) + b3).';
fprintf('Export check: max |P_net - P_manual| = %.3g\n', ...
    max(abs(P_net(:) - P_man(:))));
if max(abs(P_net(:) - P_man(:))) > 1e-10
    error('export_az3166_headers:mismatch', ...
        'Manual forward pass does not reproduce the network.');
end

% Self-check 2: the same maths in float32, which is what the device does.
% This predicts how far the C forward pass can drift from MATLAB.
sW1 = single(W1); sb1 = single(b1);
sW2 = single(W2); sb2 = single(b2);
sW3 = single(W3); sb3 = single(b3);
Zs = single(Z);
P_f32 = softmax_cols(sW3 * tanh(sW2 * tanh(sW1 * Zs.' + sb1) + sb2) + sb3).';
fprintf('Export check: max |P_net - P_float32| = %.3g\n', ...
    max(abs(P_net(:) - double(P_f32(:)))));

out_dir = fullfile(cfg.root, 'deploy', 'az3166', 'include');
if ~isfolder(out_dir)
    mkdir(out_dir);
end
if nargin < 5 || isempty(n_train)
    n_train = NaN;
end

write_az3166_model_weights(fullfile(out_dir, 'model_weights.h'), ...
    net, model, cfg, n_train, test_acc, val_acc);
write_az3166_dsp_tables(fullfile(out_dir, 'dsp_tables.h'), cfg);
end

% -------------------------------------------------------------------------
function P = softmax_cols(S)
%SOFTMAX_COLS  Softmax over the class axis (dim 1) of a 3 x n score matrix.
S = S - max(S, [], 1);
E = exp(S);
P = E ./ sum(E, 1);
end
