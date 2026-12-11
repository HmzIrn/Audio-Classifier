function bad = tone_above_range(power_half, nfft, cfg)
%TONE_ABOVE_RANGE  Flag frames that are a pure tone above the pitch range.
%
%   bad = tone_above_range(power_half, nfft, cfg)
%
%   A 600 Hz sine repeats faster than the shortest searched lag, so the
%   autocorrelation also peaks at 300 Hz (every second period) or 200 Hz.
%   Reporting that subharmonic would be wrong. This guard marks a frame when
%   most of its energy sits around one spectral line above cfg.f0_max_hz.
%   Real speech and music spread their energy over many harmonics and are not
%   flagged.
%
%   power_half  n_frames x (nfft/2+1) one-sided power spectrum
%   nfft        FFT length used to compute it

freqs = (0:nfft / 2)' * cfg.fs / nfft;
total = sum(power_half, 2);
total(total <= 0) = 1;

[~, peak_bin] = max(power_half, [], 2);
peak_hz = freqs(peak_bin);
near_peak = abs(freqs.' - peak_hz) <= cfg.pitch_tone_bw_hz;
fraction = sum(power_half .* near_peak, 2) ./ total;

bad = peak_hz > cfg.f0_max_hz & fraction > cfg.pitch_tone_energy_fraction;
end
