# AZ3166 (MXChip IoT DevKit) float32 deployment

End-to-end deployment of the speech / music / noise classifier on the
AZ3166: 3 s capture from the onboard microphone, 63 features, z-score, a
small float32 MLP, and the result on the OLED. No Wi-Fi and no Azure SDK, so
the 256 KB SRAM is free for the capture buffer and the feature extractor.

The MATLAB pipeline of the project (`src/`, `config.m`) is untouched. The
deployment uses its own copy of the DSP that runs causally, so a clip can be
filtered while the samples arrive.

## 1. What is where

| Path | Purpose |
|---|---|
| `deploy/matlab/az3166_cfg.m` | `config()` plus the two values that must differ on the device (float32 epsilon, filter switch check) |
| `deploy/matlab/deploy_features.m` | the 63 features exactly as the firmware computes them |
| `deploy/matlab/deploy_pitch.m` | autocorrelation pitch, 640-sample frames, hop 160 |
| `deploy/matlab/deploy_causal_bandpass.m` | forward-only 4-section band-pass (the device cannot filter backwards) |
| `deploy/matlab/train_az3166_model.m` | trains the noise-augmented `[64 32]` MLP on the causal features, checks accuracy, exports |
| `deploy/matlab/export_az3166_headers.m` | writes the two C headers (weights, DSP tables) |
| `deploy/matlab/make_parity_fixtures.m` | writes the MATLAB reference values for the host test |
| `deploy/az3166/include/*.h` | generated tables, weights, C interfaces |
| `deploy/az3166/src/*.c` | filter, FFT, feature extractor, MLP, pipeline |
| `deploy/az3166/src/main.cpp` | the IDLE / RECORDING / PREDICTING / RESULT state machine |
| `deploy/az3166/test_host/` | host build of the same C code plus the parity harness |
| `deploy/az3166/platformio.ini` | build configuration |

## 2. Preprocessing contract (MATLAB and C agree on this)

```
int16 capture, 48000 samples at 16 kHz
  -> subtract the mean of the int16 buffer, divide by the peak
     (x = (pcm - mean) / (32768 * peak))
  -> causal forward-only band-pass, 4 biquads, 80-7000 Hz, one gain
  -> 298 frames (400 samples, hop 160):
       ZCR, RMS, log10 energy, spectral centroid, and 40 mel energies
       from ONE 512-point real FFT per frame, then 13 MFCCs (c1..c13)
  -> delta-MFCC over +/-2 frames, edge frames repeated (5-frame ring)
  -> 297 pitch frames (640 samples, hop 160): DC removal, normalized
     autocorrelation, lags 32..266, voicing thresholds, above-range tone
     guard, half-lag check, parabolic interpolation
  -> mean and std over frames (N-1 denominator, like MATLAB std)
  -> z = (x - mu) * inv_sigma
  -> tanh(64) -> tanh(32) -> softmax(3)
```

Choices that matter:

* **Causal filter.** `src/apply_bandpass.m` runs forwards and backwards
  (zero phase) and needs the whole clip twice. The device runs the same
  Butterworth design once, forwards, so the features differ from the project
  pipeline. The model is therefore **retrained on the causal features**
  (`train_az3166_model.m`), not reused from `models/classifier.mat`.
* **96 KB int16 buffer (option 1).** The full capture stays as int16, so the
  DC mean and the peak are known before framing. Frames are converted to
  float32 on the fly into a 1024-sample ring of filtered samples; nothing
  else is stored per frame.
* **One FFT per frame.** The 512-point spectrum feeds both the mel filterbank
  and the spectral centroid.
* **Welford** running mean and variance across the frames, so no per-frame
  array is needed.
* **float32 everywhere**, with `cfg.eps` set to the float32 machine epsilon in
  both MATLAB and C so `log(0 + eps)` cannot differ between them.

## 3. Retrain and re-export (MATLAB)

From the repository root, with `startup` already run:

```matlab
train_az3166_model                       % retrains and exports the headers
make_parity_fixtures                     % writes the parity reference CSV
```

`train_az3166_model` caches the deploy features in
`data/processed/deploy_features_az3166.mat` (gitignored); pass
`train_az3166_model('force_recompute', true)` after changing the DSP. It
writes `models/model_az3166_deploy.mat`, both headers, and
`results/tables/az3166_deploy_accuracy.csv`.

## 4. Host parity test (C firmware code vs MATLAB)

```bash
# 1. MATLAB writes the reference values for 5 clips from demo/samples
matlab -batch "startup; make_parity_fixtures"

# 2. build the same C files the firmware uses and compare
deploy/az3166/test_host/run_parity.sh
```

The harness reads each WAV as int16 exactly as it is stored, runs
`az_pipeline_run`, and compares every feature and every probability with the
MATLAB value: `|c - m| <= 1e-4 + 1e-4 * |m|`, and the label must match. The
exit code is non-zero if any clip fails. Last run of this branch:

```
clip                   label  expect max|df|    max|dP|    verdict
speech_test_1.wav      speech speech 0.00439    6.72e-25   PASS
speech_test_2.wav      speech speech 0.0022     1.16e-15   PASS
music_test_1.wav       music  music  0.00687    1.92e-30   PASS
noise_test_1.wav       noise  noise  0.00781    5.28e-16   PASS
noise_test_2_snr10.wav noise  noise  0.0167     6.96e-05   PASS

5 clip(s), 0 failure(s)
```

The largest absolute feature difference sits on the spectral centroid (values
around 800-1500 Hz), which is about 2e-5 relative. The probabilities agree to
1e-15 or better on four clips; the noisy clip is the worst case at 7e-5
absolute on a 0.0017 probability, still inside the 1e-4 limit.

## 5. Build and flash

PlatformIO (recommended, scriptable):

```bash
cd deploy/az3166
pio run                 # build
pio run -t upload       # flash over the on-board ST-Link (default protocol)
pio device monitor      # serial log, 115200 baud
```

Arduino IDE alternative: install the **MXChip** board package (board file
`AZ3166`), open `deploy/az3166/src/main.cpp`, copy `deploy/az3166/include/*.h`
next to it, and set *Tools > Board > AZ3166* and the correct serial port. The
AZ3166 is flashed through its own ST-Link with the usual upload button.

Build settings that matter:

* `-mfpu=fpv4-sp-d16 -mfloat-abi=hard` — the Cortex-M4F FPU. Without it every
  float operation is a software call and inference becomes several times
  slower.
* `-DAZ_USE_CMSIS_DSP=1` — use `arm_biquad_cascade_df1_f32` and
  `arm_rfft_fast_f32`. `az_dsp.h` checks for `arm_math.h` with
  `__has_include`; if the core has no CMSIS-DSP the build still works with the
  portable kernels and the serial log says `dsp: portable C` instead of
  `dsp: CMSIS-DSP`.
* Wi-Fi and the Azure SDK are not started, so their buffers never take SRAM.

CMSIS stores the biquad denominator coefficients with the opposite sign of
MATLAB, so `az_dsp_cmsis.c` negates `a1` and `a2` when it copies the exported
SOS rows. `az_dsp_selftest()` filters a known impulse at start-up and returns
0 if the kernels disagree; the firmware then shows `DSP self-test FAILED`
instead of the start prompt.

## 6. Memory

Measured on the host build of the same C files (`nm --size-sort`), sizes are
the same on the device because the arrays are static and `int16_t`/`float` are
32/16 bit on both:

| Object | Size |
|---|---|
| `s_pcm`, the int16 capture buffer | 96,000 B |
| `s_ext`, feature extractor state (ring, FFT buffers, pitch buffers) | 47,072 B |
| portable FFT scratch (`re`/`im` for 512 and 2048) | 32,768 B, not built with CMSIS |
| MLP activations | 636 B |
| **static RAM, CMSIS build** | **about 144 KB** |
| **static RAM, portable build** | **about 176 KB** |

That leaves about 110 KB (CMSIS) or 80 KB (portable) of the 256 KB SRAM for
the stack, the I2S DMA buffers, the OLED library and the Arduino core. Flash
holds the weights (about 26 KB of `float`), the DSP tables (about 4 KB) and
the code; the whole firmware is far below the 1 MB internal flash.

## 7. Device bench test

No AZ3166 was connected while this was written, so the steps below are the
check to run on the board:

1. `cd deploy/az3166 && pio run -t upload && pio device monitor`
2. The serial log must show `dsp: CMSIS-DSP` (or `dsp: portable C` when the
   core has no CMSIS-DSP) and `AZ3166 audio classifier ready`. If it shows
   `DSP self-test FAILED`, the biquad sign convention is wrong for this core.
3. The OLED shows `Audio Classifier` / `Press A: Record 3s` (IDLE).
4. Press **A**: the screen shows `Recording...` and the elapsed time counts
   from `0.0 / 3.0 s` to `3.0 / 3.0 s`. Pressing A again does nothing.
   Pressing **B** stops the capture and returns to IDLE.
5. After 3 s the screen shows `Analyzing...`, then the label, the confidence,
   the three probabilities, the inference time in ms and `Press B to reset`.
6. Press **B**: the buffers are cleared and the screen returns to IDLE.
   Repeat five times with the same sound; the label and the serial feature
   dump must stay stable (no filter-state drift, no memory growth).
7. If the recorded sound is distorted or plays at half speed, the codec is
   delivering interleaved stereo pairs. Set `RECORD_STEREO_PAIRS` to 1 at the
   top of `src/main.cpp`; the callback then averages each pair.

## 8. Accuracy of the deployed model

`models/model_az3166_deploy.mat`, trained on the causal features with one
noisy copy per training row (7560 rows), evaluated on the project splits:

| Condition | Accuracy |
|---|---|
| clean validation | 0.8938 |
| clean test | 0.8840 |
| test, gaussian 20 dB | 0.8889 |
| test, gaussian 10 dB | 0.8691 |
| test, gaussian 5 dB | 0.8543 |
| test, gaussian 0 dB | 0.8370 |
| test, gaussian -5 dB | 0.7531 |

The clean test accuracy is above the project target of 0.85 and well above
the hard gate of 0.75. It is about 9 points below the 0.9778 of the
zero-phase pipeline in `models/classifier.mat`, which is the price of the
causal filter and of the noise-augmented training. The noise-augmented model
keeps -5 dB at 0.75, where the clean model of the project pipeline drops to
0.33. `results/tables/az3166_deploy_accuracy.csv` holds the same numbers.

## 9. Limits of this work

* The firmware was **not flashed or run on hardware** here. The C pipeline is
  verified on the host against MATLAB; the device-only parts (I2S capture
  through `AudioClassV2`, OLED, buttons, CMSIS kernels) are not.
* The ARM build was **not run** on this machine (no PlatformIO or
  `arm-none-eabi-gcc` installed). The memory numbers come from the host build
  of the same static arrays; run `pio run` and check the size report on the
  build machine.
* `models/model_az3166_deploy.mat` belongs to the causal pipeline. Do not
  feed it features from `src/extract_features.m`, and do not use
  `models/classifier.mat` with this firmware.
* The band-pass is causal, so the features are not identical to the project
  pipeline. That is why the model is retrained instead of reused.
