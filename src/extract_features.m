function f = extract_features(x, cfg)
%EXTRACT_FEATURES  Build the fixed 63-value feature vector for one clip.
%
%   f = extract_features(x, cfg) returns a 1 x 63 row vector.
%
%   This is the ONLY place where the feature vector is assembled
%   (DECISIONS.md rule 1.3). Training, evaluation, noise tests and the demo
%   must all call this function.
%
%   Order (DECISIONS.md section 2):
%     1-13   MFCC mean             14-26  MFCC std
%     27-39  delta-MFCC mean       40-52  delta-MFCC std
%     53-54  ZCR mean, std         55-56  RMS mean, std
%     57-58  log energy mean, std  59-60  spectral centroid mean, std
%     61-63  pitch f0 mean, f0 std, voiced ratio  (Sprint 2)

x = x(:);

% Normalise inside the pipeline as well, so the features do not depend on the
% input gain (load_audio already normalises files read from disk).
x = x - mean(x);
peak = max(abs(x));
if peak > 0
    x = x / peak;
end

% Optional band-pass: removes DC/rumble and high hiss. This is LTI filtering,
% so only the magnitude response changes the spectrum.
if cfg.use_filter
    x = apply_bandpass(x, cfg);
end

% MFCC and its first time derivative (how the cepstrum changes between frames).
C = mfcc_custom(x, cfg);
D = delta_mfcc(C, cfg.delta_window);

% Per-frame time/spectrum features.
ff = frame_features(x, cfg);

% Assemble in the fixed order. Keep every block explicit so the viva can
% point at each index range.
f = zeros(1, cfg.N_FEATURES);
f(1:13)  = mean(C, 1);
f(14:26) = std(C, 0, 1);
f(27:39) = mean(D, 1);
f(40:52) = std(D, 0, 1);
f(53)    = mean(ff.zcr);
f(54)    = std(ff.zcr);
f(55)    = mean(ff.rms);
f(56)    = std(ff.rms);
f(57)    = mean(ff.log_energy);
f(58)    = std(ff.log_energy);
f(59)    = mean(ff.centroid);
f(60)    = std(ff.centroid);

% Pitch statistics over the voiced frames only (DECISIONS.md section 2).
% f0 is 0 for unvoiced frames, so the mean and std use just the frames where
% the autocorrelation says a period exists. A clip with no voiced frame gets
% zeros, never NaN.
[f0, voiced] = pitch_autocorr(x, cfg);
if any(voiced)
    f(61) = mean(f0(voiced));
    f(62) = std(f0(voiced));
end
f(63) = mean(voiced);
end

function D = delta_mfcc(C, window)
%DELTA_MFCC  Regression slope of each MFCC over +/- window frames.
% The formula is the standard delta: sum n*(c(t+n)-c(t-n)) / (2*sum n^2).
% Edges repeat the first/last frame so every frame gets a value.
n_frames = size(C, 1);
P = [repmat(C(1, :), window, 1); C; repmat(C(end, :), window, 1)];
D = zeros(size(C));
den = 2 * sum((1:window) .^ 2);
for t = 1:n_frames
    acc = zeros(1, size(C, 2));
    for n = 1:window
        acc = acc + n * (P(t + window + n, :) - P(t + window - n, :));
    end
    D(t, :) = acc / den;
end
end
