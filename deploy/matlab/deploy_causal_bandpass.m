function y = deploy_causal_bandpass(x, cfg)
%DEPLOY_CAUSAL_BANDPASS  Forward-only band-pass, as it runs on the device.
%
%   y = deploy_causal_bandpass(x, cfg)
%
%   src/apply_bandpass.m filters forwards and then backwards (zero phase).
%   That needs the whole clip and a second pass, which is not possible while
%   the samples are still arriving from the microphone. The device runs the
%   same Butterworth design one time, forwards only, so the phase response
%   does not cancel and the output is delayed by the filter's group delay.
%   Only the magnitude response still decides which frequencies are kept.
%
%   The coefficients come from src/design_filters.m, unchanged: order 4,
%   80 Hz to 7000 Hz at 16 kHz, 4 second-order sections and one gain.
%
%   State handling matters: sosfilt is called once over the whole clip, so
%   the state of each biquad carries from frame to frame exactly as the
%   streaming device code does.

x = x(:);
f = design_filters(cfg);

% Forward pass only. The separate gain f.g keeps the passband at 1.
y = sosfilt(f.sos, x) * f.g;
end
