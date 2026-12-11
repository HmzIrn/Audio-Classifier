function feat = frame_features(x, cfg)
%FRAME_FEATURES  Per-frame time and spectrum features.
%
%   feat = frame_features(x, cfg) returns a struct with one value per frame:
%     feat.zcr         zero-crossing rate (crossings per sample)
%     feat.rms         root mean square amplitude
%     feat.log_energy  log10(sum(x.^2) + eps)
%     feat.centroid    spectral centroid in Hz
%
%   ZCR and RMS describe the waveform directly. The centroid uses the FFT of
%   the windowed frame and tells where the spectrum is centred: low for bass
%   and hum, high for hiss and bright sounds.

frames = frame_signal(x, cfg);
n_frames = size(frames, 1);

% Time-domain features. A crossing happens when consecutive samples have
% opposite signs.
zcr = zeros(n_frames, 1);
rms = zeros(n_frames, 1);
log_energy = zeros(n_frames, 1);
for k = 1:n_frames
    f = frames(k, :);
    % Treat only values within cfg.zcr_threshold of zero as zero. This
    % removes numerical sign flips, which keeps the feature gain-invariant.
    f(abs(f) < cfg.zcr_threshold) = 0;
    nz = find(f ~= 0);
    if isempty(nz)
        zcr(k) = 0;
    else
        % Count sign changes between the non-zero samples. Ignoring zeros
        % means a + -> 0 -> - transition still counts as one crossing.
        zcr(k) = sum(diff(sign(f(nz))) ~= 0) / cfg.frame_len;
    end
    rms(k) = sqrt(mean(f .^ 2));
    log_energy(k) = log10(sum(f .^ 2) + cfg.eps);
end

% Spectrum of each windowed frame. The Hamming window reduces leakage.
win = hamming(cfg.frame_len, 'periodic').';
X = fft(frames .* win, cfg.nfft, 2);
X = X(:, 1:cfg.nfft / 2 + 1);          % one-sided spectrum
freqs = (0:cfg.nfft / 2)' * cfg.fs / cfg.nfft;

% Spectral centroid = weighted average frequency. Squaring the magnitude
% (power spectrum) makes the main peak dominate and ignores low-level
% leakage, so the centroid stays close to the true tone frequency.
power = abs(X) .^ 2;
den = sum(power, 2);
centroid = zeros(n_frames, 1);
for k = 1:n_frames
    if den(k) > 0
        centroid(k) = sum(freqs .* power(k, :).') / den(k);
    end
end

feat.zcr = zcr;
feat.rms = rms;
feat.log_energy = log_energy;
feat.centroid = centroid;
end
