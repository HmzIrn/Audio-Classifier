function cfg = az3166_cfg()
%AZ3166_CFG  Configuration for the AZ3166 deployment pipeline.
%
%   cfg = az3166_cfg()
%
%   The deployment pipeline uses the project settings from config.m, so the
%   two pipelines cannot drift apart. Only the items that MUST differ on an
%   embedded target are changed here, and each change is listed below.
%
%   Differences from config.m (and why):
%     1. cfg.eps is the float32 machine epsilon, not the float64 one. The
%        device computes everything in float32, so the log(0) guard must use
%        the same constant in MATLAB and in C. Otherwise log10(0 + eps) would
%        differ by about 1.1 for a silent frame.
%     2. cfg.use_filter stays true, but the deployment pipeline applies a
%        causal, forward-only filter (deploy_causal_bandpass.m instead of
%        apply_bandpass.m). The zero-phase forward-backward filter needs the
%        whole clip twice and cannot run while audio is still arriving.
%
%   Everything else (fs, frame length, hop, FFT size, mel bands, MFCC count,
%   delta window, pitch frame and search range, voicing thresholds, filter
%   design) is exactly the value from config.m.

cfg = config();

% float32 machine epsilon (FLT_EPSILON in C). Used before every log().
cfg.eps = 1.1920929e-07;

% Keep the filter switch explicit: the deployment script asserts it is true,
% because the exported filter coefficients are only used when it is true.
if ~cfg.use_filter
    error('az3166_cfg:filterOff', ...
        ['The deployment pipeline assumes the band-pass is ON. ' ...
         'Set cfg.use_filter = true in config.m.']);
end
end
