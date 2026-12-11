function [f0, voiced] = pitch_autocorr(x, cfg)
%PITCH_AUTOCORR  Estimate pitch with the autocorrelation method (primary).
%
%   [f0, voiced] = pitch_autocorr(x, cfg)
%
%   A periodic signal repeats after one period T. Its autocorrelation
%   r[L] = sum x[t]*x[t-L] is therefore large at L = T, 2T, ... . We frame the
%   clip (40 ms frames, 10 ms hop), remove each frame mean, and search the
%   normalized autocorrelation peak between the lags for 500 Hz and 60 Hz.
%
%   f0      estimated fundamental frequency per frame (Hz; 0 if unvoiced)
%   voiced  true when the normalized peak >= cfg.voicing_acf_threshold and
%           the frame RMS > cfg.voicing_rms_threshold
%
%   DECISIONS.md section 2. The autocorrelation is computed with an FFT
%   (Wiener-Khinchin), so the whole clip is fast enough for 4590 clips.

x = x(:);
W = cfg.pitch_frame_len;
H = cfg.pitch_hop_len;
n_frames = 1 + floor((numel(x) - W) / H);
if n_frames < 1
    error('pitch_autocorr:tooShort', ...
        'Signal is shorter than one pitch frame (%d samples).', W);
end

% Rows are frames, columns are samples inside a frame.
idx = (0:W - 1)' + (0:n_frames - 1) * H + 1;
frames = x(idx).';
frames = frames - mean(frames, 2);          % remove DC before correlation

% FFT-based autocorrelation. Zero-padding to at least 2W avoids the circular
% wrap-around, so the first W values are the linear autocorrelation.
nfft = 2 ^ nextpow2(2 * W);
spectrum = fft(frames, nfft, 2);
acf = real(ifft(abs(spectrum) .^ 2, [], 2));
acf = acf(:, 1:W);
lag0 = acf(:, 1);
lag0(lag0 == 0) = 1;                        % silence: avoid 0/0
nacf = acf ./ lag0;

lag_min = ceil(cfg.fs / cfg.f0_max_hz);     % shortest lag (500 Hz)
lag_max = floor(cfg.fs / cfg.f0_min_hz);    % longest lag (60 Hz)
peak = nacf(:, lag_min + 1:lag_max + 1);
[peak_value, offset] = max(peak, [], 2);
lag = lag_min + offset - 1;

% A pure tone above the searched range repeats faster than lag_min. It has no
% in-range fundamental, so mark those frames unvoiced instead of reporting a
% subharmonic.
above = tone_above_range(spectrum(:, 1:nfft / 2 + 1), nfft, cfg);

rms_frame = sqrt(mean(frames .^ 2, 2));
f0 = zeros(n_frames, 1);
voiced = false(n_frames, 1);

for k = 1:n_frames
    if rms_frame(k) <= cfg.voicing_rms_threshold || above(k) || ...
            peak_value(k) < cfg.voicing_acf_threshold
        continue;
    end

    L = lag(k);

    % A peak at the shortest lag can mean the true period is shorter than the
    % search range (for example a 600 Hz tone). Reject it if the correlation
    % just below the range is higher.
    if L == lag_min && lag_min > 1 && nacf(k, lag_min) >= nacf(k, lag_min + 1)
        continue;
    end

    % Octave check: if half the lag correlates almost as well, take the
    % smaller lag. This prevents 75 Hz being reported for a 150 Hz complex.
    while L / 2 >= lag_min
        half = round(L / 2);
        if nacf(k, half + 1) >= cfg.pitch_octave_ratio * nacf(k, L + 1)
            L = half;
        else
            break;
        end
    end

    % Parabolic interpolation between the three samples around the peak gives
    % a fractional lag and a smoother f0 estimate.
    if L > lag_min && L < lag_max
        a = nacf(k, L);
        b = nacf(k, L + 1);
        c = nacf(k, L + 2);
        den = a - 2 * b + c;
        if abs(den) > cfg.eps
            delta = 0.5 * (a - c) / den;
            if abs(delta) <= 0.5
                L = L + delta;
            end
        end
    end

    f0(k) = cfg.fs / L;
    voiced(k) = true;
end
end
