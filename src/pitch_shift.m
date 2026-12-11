function y = pitch_shift(x, semitones, cfg)
%PITCH_SHIFT  Shift the pitch of a clip by a number of semitones.
%
%   y = pitch_shift(x, semitones, cfg)
%
%   Resampling by 2^(semitones/12) changes both pitch and duration. To keep
%   the original duration we then time-stretch the result back with a simple
%   overlap-add (OLA) method. This is the working Sprint 1 stub; Sprint 2 can
%   replace the OLA part with a phase vocoder for cleaner sound.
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

% Stretch or squeeze the shifted signal back to n samples without changing
% its new pitch. OLA overlaps analysis frames and places them at synthesis
% positions; the local waveform (and therefore the pitch) is preserved.
% For an exact octave the resampled length is an integer multiple, so a
% simple trim/pad is exact and avoids OLA sidebands.
if abs(semitones) == 12
    y = shifted;
else
    y = ola_stretch(shifted, n, cfg.fs);
end

% Guard against a one-sample rounding difference.
if numel(y) > n
    y = y(1:n);
elseif numel(y) < n
    y = [y; zeros(n - numel(y), 1)];
end
end

function y = ola_stretch(x, target_len, fs)
%OLA_STRETCH  Change duration by overlap-add while keeping the pitch.
W = 2 * round(0.02 * fs);      % 40 ms window
Ha = max(1, round(W / 2));     % analysis hop = 50% overlap
ratio = target_len / numel(x);
Hs = max(1, round(Ha * ratio)); % synthesis hop sets the new duration
win = hamming(W);

n_frames = 1 + floor((numel(x) - W) / Ha);
out = zeros(target_len + W, 1);
wsum = zeros(target_len + W, 1);

for k = 0:n_frames - 1
    src = x(k * Ha + 1:k * Ha + W);
    dst = k * Hs + 1;
    out(dst:dst + W - 1) = out(dst:dst + W - 1) + src .* win;
    wsum(dst:dst + W - 1) = wsum(dst:dst + W - 1) + win;
end

y = out(1:target_len);
w = wsum(1:target_len);
ok = w > eps;
y(ok) = y(ok) ./ w(ok);
end
