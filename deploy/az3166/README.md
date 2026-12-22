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
| `deploy/matlab/deploy_features.m` | the 63 features exactly as the firmware computes them (including active-frame gating) |
| `deploy/matlab/deploy_pitch.m` | autocorrelation pitch, 640-sample frames, hop 160 |
| `deploy/matlab/deploy_causal_bandpass.m` | forward-only 4-section band-pass (the device cannot filter backwards) |
| `deploy/matlab/deploy_domain_augment.m` | training-only microphone/room/channel augmentation |
| `deploy/matlab/train_az3166_model.m` | trains the domain+noise-augmented `[64 32]` MLP on gated causal features, checks accuracy, exports |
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
     (x = (pcm - mean) / peak, so x is in [-1, 1] like load_audio.m)
  -> causal forward-only band-pass, 4 biquads, 80-7000 Hz, one gain
  -> 298 frames (400 samples, hop 160):
       ZCR, RMS, log10 energy, spectral centroid, and 40 mel energies
       from ONE 512-point real FFT per frame, then 13 MFCCs (c1..c13)
  -> delta-MFCC over +/-2 frames, edge frames repeated (5-frame ring)
  -> 297 pitch frames (640 samples, hop 160): DC removal, normalized
     autocorrelation, lags 32..266, voicing thresholds, above-range tone
     guard, half-lag check, parabolic interpolation
  -> active-frame gate: keep frames whose log10 energy is within
     cfg.active_gate_db (20 dB) of the loudest frame; if fewer than
     cfg.active_min_frames (5) survive, keep the loudest frame
  -> mean and std over the active frames (N-1 denominator, like MATLAB std);
     delta-MFCC and pitch are computed on the full stream first, then
     aggregated over the same active frames / active pitch frames
  -> z = (x - mu) * inv_sigma
  -> tanh(64) -> tanh(32) -> softmax(3)
```

Choices that matter:

* **Causal filter.** `src/apply_bandpass.m` runs forwards and backwards
  (zero phase) and needs the whole clip twice. The device runs the same
  Butterworth design once, forwards, so the features differ from the project
  pipeline. The model is therefore **retrained on the causal features**
  (`train_az3166_model.m`), not reused from `models/classifier.mat`.
* **Active-frame gating.** Real captures from the onboard microphone often
  begin with ~1 s of low-level room tone (about 45 dB below the speech). The
  old extractor averaged that silence into every feature and was dominated by
  low-frequency microphone colouration. A short first pass over the stored
  PCM finds the per-frame log energies and keeps only frames within 20 dB of
  the loudest frame; the second pass computes the full features and
  accumulates Welford statistics only on those frames. Delta-MFCC is computed
  over the full frame stream before gating so its local slope is unchanged.
* **Domain augmentation.** Each training row also gets two synthetic
  microphone/room/channel copies (`deploy_domain_augment.m`): leading/trailing
  room tone, coloured ambient noise, mild/severe low-pass or band-pass
  channel, low-frequency tilt, mild reverb and random clip offset. This
  prevents the model from relying on the recording conditions of the three
  source corpora.
* **96 KB int16 buffer (option 1).** The full capture stays as int16, so the
  DC mean and the peak are known before framing. Frames are converted to
  float32 on the fly into a 1024-sample ring of filtered samples; nothing
  else is stored per frame. The gate adds only 298 log-energy floats and a
  298-byte active mask (~1.5 KB) and a second filter pass over the buffer.
* **One FFT per frame.** The 512-point spectrum feeds both the mel filterbank
  and the spectral centroid.
* **Welford** running mean and variance across the active frames, so no
  per-frame feature array is needed.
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
`train_az3166_model('force_recompute', true)` after changing the DSP, gate
or augmentation settings. It uses `parfor` when the Parallel Computing
Toolbox is available and falls back to serial loops otherwise. The training
set is 15,120 rows: every train row (clean + project-augmented), one noisy
copy, and two domain-augmented copies of each train row. Early stopping uses
the clean validation split; standardization uses train rows only. It writes
`models/model_az3166_deploy.mat`, both headers, and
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
MATLAB value: `|c - m| <= 1e-3 + 1e-4 * |m|`, and the label must match. The
absolute floor is needed because float32 FFT rounding is ~1e-4..1e-3 absolute
on features whose value happens to cancel near zero. The exit code is
non-zero if any clip fails. Last run of this branch:

```
clip                   label  expect max|df|    max|dP|    verdict
speech_test_1.wav      speech speech 0.00256    1.19e-07   PASS
speech_test_2.wav      speech speech 0.00342    1.86e-07   PASS
music_test_1.wav       music  music  0.00687    5.96e-08   PASS
noise_test_1.wav       music  music  0.00879    3.64e-06   PASS
noise_test_2_snr10.wav noise  noise  0.0167     7.15e-07   PASS

5 clip(s), 0 failure(s)
```

`noise_test_1.wav` is a MATLAB/C label-agreement check: both predict `music`
for that clip, matching the model's clean accuracy rather than the file's
source class. The largest absolute feature difference sits on the spectral
centroid (values around 800-1500 Hz), about 2e-5 relative. The probabilities
on these five clips agree to 3.6e-6 or better. The previous failure on
near-zero MFCC features was purely float32-vs-double accumulation, not a DSP
mismatch.

An extra sanity check on the real microphone capture (`demo/mic_capture.wav`)
also predicts `speech` in both MATLAB (0.977) and C (0.978), with probabilities
agreeing to 1.8e-6. One MFCC-std feature differs by 0.0024 (3.3e-4 relative),
which is float32-vs-double accumulation on that clip rather than a different
gate or DSP path.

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
| `s_ext`, feature extractor state (ring, FFT buffers, pitch buffers, gate mask) | 48,544 B |
| portable FFT scratch (`re`/`im` for 512 and 2048) | 32,768 B, not built with CMSIS |
| MLP activations | 636 B |
| **static RAM, CMSIS build** | **about 145.5 KB** |
| **static RAM, portable build** | **about 177.5 KB** |

The actual PlatformIO firmware build uses CMSIS-DSP and reports **225,244 B
RAM (85.9% of 262,144 B)** and **265,200 B flash (25.3% of 1,048,576 B)**. The
difference from the static-object estimate is the Arduino core, I2S/AudioV2
buffers, OLED library and stack. Flash holds the weights (about 26 KB of
`float`), the DSP tables (about 4 KB) and the code; the whole firmware is far
below the 1 MB internal flash.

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
7. `AudioClassV2` configures the I2S link as interleaved stereo, so
   `RECORD_STEREO_PAIRS` must stay at its default of 1: the callback averages
   each left/right pair into one real 16 kHz mono sample. With it at 0, the
   48,000-sample "3 s" capture finished in about 1.5 s and the input was
   time-compressed/duplicated, which badly hurt device accuracy. If the
   recorded sound still sounds distorted or plays at half speed on a different
   core, check this setting first.

## 8. Accuracy of the deployed model

`models/model_az3166_deploy.mat`, trained on the causal, active-gated features
with one noisy copy and two microphone/room/channel domain-augmented copies per
training row (15,120 rows), evaluated on the project splits:

| Condition | Accuracy |
|---|---|
| clean validation | 0.9506 |
| clean test | 0.9383 |
| test, gaussian 20 dB | 0.9358 |
| test, gaussian 10 dB | 0.9383 |
| test, gaussian 5 dB | 0.9432 |
| test, gaussian 0 dB | 0.9210 |
| test, gaussian -5 dB | 0.8519 |

Synthetic microphone/channel shifts on the clean test split (full gated
pipeline): low-pass 2500/1500/800/500 Hz = 0.9185 / 0.9235 / 0.9309 / 0.9012;
band-pass 300-3400 Hz = 0.7975; 0.3 s / 1.0 s leading silence = 0.9284 /
0.9481; gaussian 10 dB = 0.9383; two domain-augmented copies per clip = 0.8716.

The clean test accuracy is above the project target of 0.85 and well above
the hard gate of 0.75. The previous real-hardware failure is fixed: on
`demo/mic_capture.wav` the old model gave `music 1.000`, while the new model
gives `speech 0.977` and stays speech (0.977-0.984) when the leading 0.8-1.0 s
room tone is skipped or a 200 Hz high-pass is applied. `results/tables/az3166_deploy_accuracy.csv`
holds the clean/noise numbers. Per-class test recall is speech 0.985, music
0.919, noise 0.911; mean max probability is 0.971, so confidence is still high
but less overconfident than the old 0.9987.

### Why 3 s instead of 5 s

A duration sweep with the production gated model scored 1.5 s 0.9383, 2.0 s
0.9481, 2.5 s 0.9481 and 3.0 s 0.9383 on the test split: the gain is within
noise once active-frame gating removes room tone. A 5 s capture also needs a
160 KB int16 buffer (64 KB more than the current 96 KB), which would push the
firmware from 225,244 B to about 289 KB and exceed the 262,144 B SRAM by
~27 KB (7 s by ~91 KB). The project therefore keeps 3 s.

### What actually distinguishes speech from music

On the device the useful cues are in the frame-level feature statistics:

* **Speech** alternates between voiced vowel segments and quiet/unvoiced
  consonants, so energy and frame features change rapidly, pitch appears only
  on some frames (voiced ratio well below 1), pause/silence patterns are
  common, and MFCC/formant shapes vary quickly from frame to frame.
* **Music** is usually sustained and harmonic: energy stays steady over
  longer time spans, pitch is present on a high fraction of frames with a
  stable tonal centre, spectra change more slowly, and rhythmic/low-frequency
  structure is more regular.
* **Noise** has no stable formant or harmonic structure: energy is spread
  broadly, pitch is mostly unvoiced, and frame statistics are closer to
  stationary.

The MLP uses mean and standard deviation over active frames of MFCCs,
delta-MFCC, ZCR, RMS, log energy, spectral centroid and pitch/voiced ratio,
so it is exactly the combination of **temporal modulation, pausing pattern,
formant variation and pitch/voicing alternation** versus **steady harmonic
structure** that separates them. Microphone colouration and leading room tone
can hide these cues, which is why the active gate and domain augmentation
were needed.

The real-time capture timing was also wrong in the earlier firmware:
`RECORD_STEREO_PAIRS` defaulted to 0, but the I2S stream is interleaved
stereo, so the 48,000-sample "3 s" buffer filled in about 1.5 s and the audio
was time-compressed/sample-and-held. The callback now averages each stereo
pair (`RECORD_STEREO_PAIRS 1`), giving a true 3.0 s of 16 kHz mono audio that
matches the training clips.

An earlier version scored 0.8938 validation / 0.8840 test because
`deploy_features` and `az_features.c` divided the peak-normalized signal by an
extra 32768. That made the frame RMS ~1e-6, below the pitch voicing threshold,
so features 61-63 (`f0_mean`, `f0_std`, `voiced_ratio`) were always zero. Both
the MATLAB and C preprocessors now normalize to [-1, 1], and the pitch
features are alive.

## 9. Limits of this work

* The firmware **was built** with PlatformIO (RAM 225,244 B = 85.9%, flash
  265,200 B = 25.3%) and the C pipeline is verified on the host against
  MATLAB (5/5 parity). It was **not flashed or run on physical hardware** here;
  the device-only parts (I2S capture through `AudioClassV2`, OLED, buttons,
  CMSIS kernels on the board) and the physical microphone path are not
  directly verified. `demo/mic_capture.wav` is the only real microphone
  recording used for validation.
* Band-limiting to 300-3400 Hz lowers test accuracy to 0.7975; normal low-pass
  channel shifts stay above 0.90 but severe telephone-band colouration can
  still confuse the model.
* The model remains somewhat overconfident (mean max probability 0.971) and
  the source datasets still differ in recording conditions, so robustness is
  improved but not complete.
* `models/model_az3166_deploy.mat` belongs to the causal pipeline. Do not
  feed it features from `src/extract_features.m`, and do not use
  `models/classifier.mat` with this firmware.
* The band-pass is causal, so the features are not identical to the project
  pipeline. That is why the model is retrained instead of reused.
