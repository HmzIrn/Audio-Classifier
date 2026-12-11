# Theory notes (for the viva and the report)

TODO [HUMAN]: fill these sections in plain language, tied to the course.
Each method used by the project gets a short explanation and one figure or
equation. Keep extra theory (MFCC, pitch, Rayleigh/Nakagami) minimal but
correct, as required by DECISIONS.md rule 1.9.

## 1. Sampling and the sampling theorem
- Why fs = 16 kHz, Nyquist frequency, aliasing.
- What `resample` does when a file has a different sample rate.

## 2. Signals as sums of sinusoids (Fourier)
- The spectrum, the FFT, frequency bins, windowing and spectral leakage.
- Why we use a Hamming window on each frame.

## 3. LTI systems and the band-pass filter
- Impulse response, frequency response, magnitude and phase.
- Butterworth design, order, cutoff edges 80 Hz and 7000 Hz.
- Zero-phase filtering with a forward-backward `sosfilt` and reflection padding
  (`filtfilt` was numerically unstable on the high-order SOS); why the output
  length is preserved.

## 4. Frame-based features
- Zero-crossing rate, RMS, log energy, spectral centroid.
- What each one shows for speech vs music vs noise.

## 5. MFCC
- Mel scale, triangular filterbank, log energies, DCT-II.
- Why c0 is dropped and why deltas are added.

## 6. Pitch
- Autocorrelation and the normalized ACF peak; voicing rule.
- Cepstrum and quefrency; comparison with the autocorrelation method.
- Pitch shifting: resampling plus time stretch.

## 7. Noise models
- Gaussian noise; Rayleigh envelope; Nakagami-m and the m parameter.
- SNR definition and how noise is scaled to hit a target SNR.
- Additive versus multiplicative (block-fading) interpretation.
