function y = apply_bandpass(x, cfg)
%APPLY_BANDPASS  Filter a signal with the zero-phase band-pass.
%
%   y = apply_bandpass(x, cfg)
%
%   The filter runs forwards and then backwards over the signal, so the phase
%   response cancels and the output has the same length as the input. This is
%   still LTI filtering: the magnitude response decides which frequencies are
%   kept. DC and very low rumble below cfg.bp_low_hz are removed, and hiss
%   above cfg.bp_high_hz is attenuated.
%
%   We use second-order sections (SOS) with reflection padding. The padding
%   gives the filter realistic samples at both ends so the start/end
%   transients do not distort the clip.

x = x(:);
f = design_filters(cfg);

% Reflect one second of samples at each end (or the whole clip if shorter).
pad = min(cfg.fs, numel(x));
xp = [flipud(x(1:pad)); x; flipud(x(end - pad + 1:end))];

% Forward pass, then backward pass. The filter gain is applied on each pass,
% so the passband magnitude stays at 1.
y = sosfilt(f.sos, xp) * f.g;
y = flipud(sosfilt(f.sos, flipud(y))) * f.g;

% Remove the padding and keep the original length.
y = y(pad + 1:pad + numel(x));
end
