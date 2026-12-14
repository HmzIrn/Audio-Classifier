function f = deploy_features(pcm, cfg)
%DEPLOY_FEATURES  The 63 features exactly as the AZ3166 firmware computes them.
%
%   f = deploy_features(pcm, cfg)
%
%   pcm  48000 int16 samples (3.0 s at 16 kHz), the same buffer the device
%        captures from the NAU88C10 microphone.
%   f    1 x 63 feature vector, DECISIONS.md order.
%
%   This is the deployment twin of src/extract_features.m. The project
%   pipeline keeps using src/extract_features.m (zero-phase filter, float64);
%   this function reproduces the embedded path (causal filter, int16 input,
%   float32-compatible constants) so that the exported weights are trained
%   and checked on the same numbers the device will produce.
%
%   Steps, in the device order:
%     1. int16 -> float: subtract the buffer mean, divide by the peak
%     2. causal forward-only band-pass (4 SOS sections, one gain)
%     3. per frame (400 samples, hop 160, 298 frames):
%          ZCR, RMS, log energy, spectral centroid, 40 mel energies,
%          13 MFCCs from ONE 512-point real FFT
%     4. delta-MFCC over +/-2 frames with edge clamping
%     5. pitch on 640-sample frames, hop 160, 297 frames
%     6. mean/std over frames (N-1 denominator, like MATLAB std)

if nargin < 2 || isempty(cfg)
    cfg = az3166_cfg();
end

pcm = double(pcm(:));
if numel(pcm) ~= cfg.clip_samples
    error('deploy_features:length', ...
        'Expected %d samples, got %d.', cfg.clip_samples, numel(pcm));
end

%% 1. DC removal and peak normalization (identical arithmetic in C) --------
% The device works on int16 counts, so the normalization is done on counts
% and only then scaled by 1/(32768*peak). Keeping the same order makes the
% rounding identical.
m = mean(pcm);
d = pcm - m;
peak = max(abs(d));
if peak > 0
    x = d / (32768 * peak);
else
    x = zeros(numel(d), 1);         % silent capture: zeros, never NaN
end

%% 2. Causal band-pass ----------------------------------------------------
x = deploy_causal_bandpass(x, cfg);

%% 3. Frame loop ----------------------------------------------------------
n_frames = 1 + floor((numel(x) - cfg.frame_len) / cfg.hop_len);   % 298
frames = x((0:cfg.frame_len - 1)' + (0:n_frames - 1) * cfg.hop_len + 1).';

% Hamming window, periodic, exactly as hamming(cfg.frame_len,'periodic').
win = 0.54 - 0.46 * cos(2 * pi * (0:cfg.frame_len - 1)' / cfg.frame_len);
win = win.';

% One real FFT per frame, shared by the MFCC path and the centroid.
spectrum = fft(frames .* win, cfg.nfft, 2);
power = abs(spectrum) .^ 2;
power_half = power(:, 1:cfg.nfft / 2 + 1);      % 257 one-sided bins
freqs = (0:cfg.nfft / 2)' * cfg.fs / cfg.nfft;

% Mel filterbank and DCT-II, the same matrices exported to dsp_tables.h.
fb = mel_filterbank(cfg);
n_mels = cfg.n_mels;
k = (0:n_mels - 1)';
D = cos(pi / n_mels * (k + 0.5) * (0:n_mels - 1));
log_mel = log(power_half * fb.' + cfg.eps);
coeffs = log_mel * D.';
C = coeffs(:, 2:cfg.n_mfcc + 1);                 % drop c0, keep c1..c13

% Delta-MFCC: regression slope over +/-2 frames, edges repeat the first and
% last frame (the 5-frame circular buffer on the device gives the same value).
w = cfg.delta_window;
P = [repmat(C(1, :), w, 1); C; repmat(C(end, :), w, 1)];
den = 2 * sum((1:w) .^ 2);
Dm = zeros(size(C));
for t = 1:n_frames
    acc = zeros(1, cfg.n_mfcc);
    for n = 1:w
        acc = acc + n * (P(t + w + n, :) - P(t + w - n, :));
    end
    Dm(t, :) = acc / den;
end

% Time and spectrum features per frame.
zcr = zeros(n_frames, 1);
rms = zeros(n_frames, 1);
log_energy = zeros(n_frames, 1);
centroid = zeros(n_frames, 1);
for t = 1:n_frames
    fr = frames(t, :);
    fr(abs(fr) < cfg.zcr_threshold) = 0;
    nz = find(fr ~= 0);
    if ~isempty(nz)
        zcr(t) = sum(diff(sign(fr(nz))) ~= 0) / cfg.frame_len;
    end
    rms(t) = sqrt(mean(fr .^ 2));
    log_energy(t) = log10(sum(fr .^ 2) + cfg.eps);
    p = power_half(t, :);
    s = sum(p);
    if s > 0
        centroid(t) = sum(freqs.' .* p) / s;
    end
end

%% 4. Pitch on 640-sample frames (297 frames) ------------------------------
[f0, voiced] = deploy_pitch(x, cfg);

%% 5. Assemble in the fixed order (DECISIONS.md section 2) -----------------
f = zeros(1, cfg.N_FEATURES);
f(1:13)  = mean(C, 1);
f(14:26) = std(C, 0, 1);
f(27:39) = mean(Dm, 1);
f(40:52) = std(Dm, 0, 1);
f(53)    = mean(zcr);
f(54)    = std(zcr);
f(55)    = mean(rms);
f(56)    = std(rms);
f(57)    = mean(log_energy);
f(58)    = std(log_energy);
f(59)    = mean(centroid);
f(60)    = std(centroid);
if any(voiced)
    f(61) = mean(f0(voiced));
    f(62) = std(f0(voiced));
end
f(63) = mean(voiced);
end
