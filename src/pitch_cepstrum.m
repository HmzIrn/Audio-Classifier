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
%   A single pure tone has a smooth log spectrum, so its cepstrum has no sharp
%   period peak. We therefore keep only cepstral candidates that are also
%   periods of the signal (autocorrelation local maxima above the voicing
%   threshold). This octave check is standard and keeps the comparison honest:
%   the cepstrum ranks the candidates, the autocorrelation verifies them.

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
nfft_c = 2 ^ nextpow2(W);
spectrum = fft(frames .* win, nfft_c, 2);
log_mag = log(abs(spectrum) + cfg.eps);
cepstrum = abs(real(ifft(log_mag, [], 2)));

% Autocorrelation of the same frames, used to verify the cepstral candidates.
nfft_a = 2 ^ nextpow2(2 * W);
spectrum_a = fft(frames, nfft_a, 2);
acf = real(ifft(abs(spectrum_a) .^ 2, [], 2));
acf = acf(:, 1:W);
lag0 = acf(:, 1);
lag0(lag0 == 0) = 1;
nacf = acf ./ lag0;

lag_min = ceil(cfg.fs / cfg.f0_max_hz);
lag_max = floor(cfg.fs / cfg.f0_min_hz);

% Candidate periods: local maxima of the normalized autocorrelation inside
% the search range that pass the voicing threshold.
cur = nacf(:, lag_min + 1:lag_max + 1);
prv = nacf(:, lag_min:lag_max);
nxt = nacf(:, lag_min + 2:lag_max + 2);
is_peak = cur >= prv & cur >= nxt & cur >= cfg.voicing_acf_threshold;

% A pure tone above the searched range must not be reported as a subharmonic.
above = tone_above_range(spectrum_a(:, 1:nfft_a / 2 + 1), nfft_a, cfg);

rms_frame = sqrt(mean(frames .^ 2, 2));
f0 = zeros(n_frames, 1);
voiced = false(n_frames, 1);

for k = 1:n_frames
    if rms_frame(k) <= cfg.voicing_rms_threshold || above(k)
        continue;
    end

    cand = find(is_peak(k, :));
    if isempty(cand)
        continue;
    end

    % Among the verified periods, the highest cepstral value wins.
    cep_values = cepstrum(k, cand + lag_min);
    [~, best] = max(cep_values);
    L = cand(best) + lag_min - 1;

    % Octave check: if half the lag repeats almost as well, take the smaller
    % lag. This prevents 75 Hz being reported for a 150 Hz complex.
    while L / 2 >= lag_min
        half = round(L / 2);
        if nacf(k, half + 1) >= cfg.pitch_octave_ratio * nacf(k, L + 1)
            L = half;
        else
            break;
        end
    end

    % Parabolic interpolation around the autocorrelation peak.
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
