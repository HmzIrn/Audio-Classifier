function [f0, voiced] = pitch_cepstrum(x, cfg)
%PITCH_CEPSTRUM  Estimate pitch with the cepstrum method (comparison).
%
%   [f0, voiced] = pitch_cepstrum(x, cfg)
%
%   The cepstrum is the inverse FFT of the log magnitude spectrum. A periodic
%   signal leaves a strong peak at a quefrency equal to one period, so the
%   peak position gives the pitch. Frames, hop and search range are the same
%   as pitch_autocorr (40 ms, 10 ms, 60-500 Hz), so the report can compare the
%   two methods fairly.
%
%   Voicing uses the same physical rule as the autocorrelation method: the
%   frame must have enough energy and must repeat at the chosen lag. This
%   keeps the voicing decision independent of which pitch estimator is used.

x = x(:);
W = cfg.pitch_frame_len;
H = cfg.pitch_hop_len;
n_frames = 1 + floor((numel(x) - W) / H);
if n_frames < 1
    error('pitch_cepstrum:tooShort', ...
        'Signal is shorter than one pitch frame (%d samples).', W);
end

idx = (0:W - 1)' + (0:n_frames - 1) * H + 1;
frames = x(idx).';
frames = frames - mean(frames, 2);

% Real cepstrum: log magnitude spectrum, then inverse FFT.
win = hamming(W, 'periodic').';
nfft = 2 ^ nextpow2(W);
spectrum = fft(frames .* win, nfft, 2);
log_mag = log(abs(spectrum) + cfg.eps);
cepstrum = abs(real(ifft(log_mag, [], 2)));

lag_min = ceil(cfg.fs / cfg.f0_max_hz);
lag_max = floor(cfg.fs / cfg.f0_min_hz);
peak_region = cepstrum(:, lag_min + 1:lag_max + 1);
[peak_value, offset] = max(peak_region, [], 2);
lag = lag_min + offset - 1;

rms_frame = sqrt(mean(frames .^ 2, 2));
f0 = zeros(n_frames, 1);
voiced = false(n_frames, 1);

for k = 1:n_frames
    if rms_frame(k) <= cfg.voicing_rms_threshold
        continue;
    end

    L = lag(k);
    frame = frames(k, :);
    energy = sum(frame .^ 2);
    if energy <= 0
        continue;
    end

    % Periodicity at the cepstral lag: the normalized autocorrelation value.
    r_here = sum(frame(1:end - L) .* frame(L + 1:end)) / energy;

    % Reject the shortest lag when the true period is just below the range
    % (for example a 600 Hz tone). The correlation at one sample less is
    % then higher, which shows the peak is clipped by the search range.
    if L == lag_min && lag_min > 1
        r_prev = sum(frame(1:end - (L - 1)) .* frame(L:end)) / energy;
        if r_prev >= r_here
            continue;
        end
    end

    if r_here < cfg.voicing_acf_threshold
        continue;
    end

    % Parabolic interpolation around the cepstral peak.
    if L > lag_min && L < lag_max
        a = cepstrum(k, L);
        b = cepstrum(k, L + 1);
        c = cepstrum(k, L + 2);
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
