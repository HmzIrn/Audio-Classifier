function y = pitch_shift(x, semitones, cfg)
%PITCH_SHIFT  Shift the pitch of a clip by a number of semitones.
%
%   y = pitch_shift(x, semitones, cfg)
%
%   Resampling by 2^(semitones/12) changes both pitch and duration. To keep
%   the original duration we time-stretch the resampled signal back with a
%   phase vocoder: short-time Fourier frames are advanced by their true phase
%   instead of by the analysis hop alone. This is the standard way to change
%   duration without changing pitch (DECISIONS.md section 2).
%
%   Positive semitones raise the pitch, negative semitones lower it.

x = x(:);
n = numel(x);
if semitones == 0
    y = x;
    return;
end

factor = 2 ^ (semitones / 12);

% Resample so the pitch moves by factor. The length becomes about n/factor.
p = 1000;
q = max(1, round(1000 * factor));
shifted = resample(x, p, q);

% For an exact octave the resampled length is an integer multiple, so a
% simple trim/pad is exact. Other shifts need the phase vocoder.
if abs(semitones) == 12
    y = shifted;
else
    y = phase_vocoder_stretch(shifted, n, cfg);
end

% Guard against a one-sample rounding difference.
if numel(y) > n
    y = y(1:n);
elseif numel(y) < n
    y = [y; zeros(n - numel(y), 1)];
end
end

function y = phase_vocoder_stretch(x, target_len, cfg)
%PHASE_VOCODER_STRETCH  Change duration while keeping the pitch.
% Each short frame is analysed with an FFT. The phase of every frequency bin
% is advanced by its own angular frequency, not just by the frame hop, so the
% waveform inside the frame keeps its pitch while the frames are placed
% farther apart (stretch) or closer together (squeeze). Overlap-add with a
% Hamming window rebuilds the signal.
x = x(:);
fs = cfg.fs;
W = 2 * round(0.5 * cfg.pitch_stretch_window_ms / 1000 * fs);  % even window
Ha = max(1, round((1 - cfg.pitch_stretch_overlap) * W));       % analysis hop
ratio = target_len / numel(x);
Hs = max(1, round(Ha * ratio));                                % synthesis hop
win = hamming(W, 'periodic');
n_frames = 1 + floor((numel(x) - W) / Ha);
if n_frames < 1
    y = [x; zeros(target_len - numel(x), 1)];
    y = y(1:target_len);
    return;
end

% Analysis: one short-time spectrum per frame.
X = zeros(W, n_frames);
for k = 0:n_frames - 1
    X(:, k + 1) = fft(x(k * Ha + 1:k * Ha + W) .* win);
end

% Phase propagation. omega is the centre frequency of each FFT bin in
% radians per sample. The measured phase change minus the expected change is
% wrapped to (-pi, pi], then added back and scaled by Hs/Ha.
omega = 2 * pi * (0:W - 1)' / W;
prev_phase = angle(X(:, 1));
acc_phase = prev_phase;
Y = zeros(W, n_frames);
Y(:, 1) = X(:, 1);
for k = 2:n_frames
    phase = angle(X(:, k));
    dphi = phase - prev_phase;
    prev_phase = phase;
    dphi = dphi - omega * Ha;
    dphi = dphi - 2 * pi * round(dphi / (2 * pi));
    acc_phase = acc_phase + (omega * Ha + dphi) * (Hs / Ha);
    Y(:, k) = abs(X(:, k)) .* exp(1i * acc_phase);
end

% Synthesis: overlap-add the time frames and undo the window weighting.
out_len = (n_frames - 1) * Hs + W;
y = zeros(out_len, 1);
wsum = zeros(out_len, 1);
for k = 1:n_frames
    frame = real(ifft(Y(:, k))) .* win;
    dst = (k - 1) * Hs + 1;
    y(dst:dst + W - 1) = y(dst:dst + W - 1) + frame;
    wsum(dst:dst + W - 1) = wsum(dst:dst + W - 1) + win .^ 2;
end
y = y ./ max(wsum, eps);
end
