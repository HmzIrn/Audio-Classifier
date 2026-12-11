function x = make_fixed_clip(cfg)
%MAKE_FIXED_CLIP  A deterministic synthetic clip used by the golden test.
%
%   It mixes three tones and a little broadband component, so every feature
%   block (MFCC, deltas, ZCR, RMS, energy, centroid) gets a non-trivial value.
%   No random numbers are used, so the golden vector is reproducible.

t = (0:cfg.clip_samples - 1)' / cfg.fs;
x = 0.70 * sin(2 * pi * 440 * t) ...
  + 0.30 * sin(2 * pi * 1000 * t) ...
  + 0.10 * sin(2 * pi * 220 * t);
end
