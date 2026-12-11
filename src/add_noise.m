function y = add_noise(x, snr_db, model, m, cfg)
%ADD_NOISE  Add noise at an exact target SNR.
%
%   y = add_noise(x, snr_db, model, m, cfg)
%
%   x       clean clip (column vector)
%   snr_db  target signal-to-noise ratio in dB
%   model   'gaussian', 'rayleigh' or 'nakagami'
%   m       Nakagami shape parameter (ignored by the other models)
%
%   SNR is the ratio of the average signal power to the average noise power
%   over the whole clip (DECISIONS.md section 5):
%
%       SNR_dB = 10*log10( Psignal / Pnoise )
%
%   We draw unit-variance noise, measure its power, and scale it by the one
%   factor that makes the equation exact. Because the power is measured over
%   the same finite clip that we return, the measured SNR matches the target
%   up to round-off.
%
%   A silent input returns silence (zeros) and never divides by zero.

if nargin < 3 || isempty(model)
    model = 'gaussian';
end
if nargin < 4
    m = 1;
end
if nargin < 5
    cfg = config(); %#ok<NASGU>
end

x = x(:);
if isempty(x)
    y = x;
    return;
end

signal_power = mean(x .^ 2);
if signal_power <= 0
    % Silence in, silence out. There is no signal to keep.
    y = zeros(size(x));
    return;
end

n = noise_models(numel(x), model, m, cfg);
noise_power = mean(n .^ 2);
if noise_power <= 0
    y = x;                                  % cannot happen, but stay safe
    return;
end

% Power ratio: target SNR -> linear ratio.
target_ratio = 10 ^ (snr_db / 10);
scale = sqrt(signal_power / (noise_power * target_ratio));
y = x + scale * n;
end
