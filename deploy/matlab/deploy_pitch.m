function [f0, voiced] = deploy_pitch(x, cfg)
%DEPLOY_PITCH  Autocorrelation pitch, frame for frame as the device runs it.
%
%   [f0, voiced] = deploy_pitch(x, cfg)
%
%   Same algorithm and thresholds as src/pitch_autocorr.m: 640-sample frames,
%   160-sample hop, DC removed per frame, normalized autocorrelation searched
%   over the lags for 500 Hz down to 60 Hz, the above-range pure-tone guard,
%   the half-lag (octave) check and parabolic interpolation.
%
%   The only difference is the spectral guard: the device has the 2048-point
%   power spectrum of the pitch frame, so the guard is computed from that
%   spectrum, exactly like this function does.

x = x(:);
W = cfg.pitch_frame_len;
H = cfg.pitch_hop_len;
n_frames = 1 + floor((numel(x) - W) / H);        % 297 frames
idx = (0:W - 1)' + (0:n_frames - 1) * H + 1;
frames = x(idx).';
frames = frames - mean(frames, 2);

% FFT-based autocorrelation (Wiener-Khinchin), zero-padded to avoid wrap.
nfft = 2 ^ nextpow2(2 * W);
spectrum = fft(frames, nfft, 2);
acf = real(ifft(abs(spectrum) .^ 2, [], 2));
acf = acf(:, 1:W);
lag0 = acf(:, 1);
lag0(lag0 == 0) = 1;
nacf = acf ./ lag0;

lag_min = ceil(cfg.fs / cfg.f0_max_hz);          % 32
lag_max = floor(cfg.fs / cfg.f0_min_hz);         % 266
peak = nacf(:, lag_min + 1:lag_max + 1);
[peak_value, offset] = max(peak, [], 2);
lag = lag_min + offset - 1;

% Pure tone above 500 Hz: energy sits around one line above f0_max_hz.
power_half = abs(spectrum(:, 1:nfft / 2 + 1)) .^ 2;
above = tone_above_range_local(power_half, nfft, cfg);

rms_frame = sqrt(mean(frames .^ 2, 2));
f0 = zeros(n_frames, 1);
voiced = false(n_frames, 1);

for k = 1:n_frames
    if rms_frame(k) <= cfg.voicing_rms_threshold || above(k) || ...
            peak_value(k) < cfg.voicing_acf_threshold
        continue;
    end

    L = lag(k);

    if L == lag_min && lag_min > 1 && nacf(k, lag_min) >= nacf(k, lag_min + 1)
        continue;
    end

    while L / 2 >= lag_min
        half = round(L / 2);
        if nacf(k, half + 1) >= cfg.pitch_octave_ratio * nacf(k, L + 1)
            L = half;
        else
            break;
        end
    end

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

% -------------------------------------------------------------------------
function bad = tone_above_range_local(power_half, nfft, cfg)
%TONE_ABOVE_RANGE_LOCAL  Same rule as src/tone_above_range.m.
freqs = (0:nfft / 2)' * cfg.fs / nfft;
total = sum(power_half, 2);
total(total <= 0) = 1;
[~, peak_bin] = max(power_half, [], 2);
peak_hz = freqs(peak_bin);
near_peak = abs(freqs.' - peak_hz) <= cfg.pitch_tone_bw_hz;
fraction = sum(power_half .* near_peak, 2) ./ total;
bad = peak_hz > cfg.f0_max_hz & fraction > cfg.pitch_tone_energy_fraction;
end
