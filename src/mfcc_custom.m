function C = mfcc_custom(x, cfg)
%MFCC_CUSTOM  Compute MFCCs from scratch.
%
%   C = mfcc_custom(x, cfg) returns a cfg.n_frames x cfg.n_mfcc matrix.
%
%   Steps (DECISIONS.md section 2):
%     1. cut the signal into 25 ms frames with a 10 ms hop
%     2. apply a Hamming window and take the FFT (size cfg.nfft)
%     3. pass the power spectrum through cfg.n_mels triangular mel filters
%     4. take the natural log of the mel energies (+ eps)
%     5. apply DCT-II along the mel axis and drop c0
%
%   The DCT decorrelates the overlapping mel energies, so the first few
%   coefficients describe the overall spectral shape. c0 is dropped because
%   it only carries the total energy, which is already in the RMS features.

frames = frame_signal(x, cfg);
win = hamming(cfg.frame_len, 'periodic').';
spectrum = fft(frames .* win, cfg.nfft, 2);
power = abs(spectrum) .^ 2;
power = power(:, 1:cfg.nfft / 2 + 1);     % one-sided spectrum

% Mel filterbank: each row sums the power in one perceptual band.
fb = mel_filterbank(cfg);
mel_energy = power * fb.';
log_mel = log(mel_energy + cfg.eps);      % natural log

% DCT-II matrix (manual, so the core code does not depend on the Audio
% Toolbox). D(k+1, n+1) = cos(pi/N * (n + 0.5) * k).
n = cfg.n_mels;
k = (0:n - 1)';
D = cos(pi / n * (k + 0.5) * (0:n - 1));
coeffs = log_mel * D.';

% Drop c0 and keep c1..c13.
C = coeffs(:, 2:cfg.n_mfcc + 1);
end
