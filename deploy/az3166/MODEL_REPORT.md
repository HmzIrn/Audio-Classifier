# Model report: AZ3166 deployment classifier (updated 2026-12-22)

Describes `models/model_az3166_deploy.mat`, exported to
`deploy/az3166/include/model_weights.h`.

## 1. Summary

| Item | Value |
|---|---|
| Model | 63 -> 64 (tanh) -> 32 (tanh) -> 3 (softmax) |
| Training | `patternnet`, `trainscg`, cross-entropy, 1000 epochs max, L2 `1e-4`, early stopping on clean validation (patience 20) |
| Parameters | 6275 |
| Training rows | 15,120 = 3,780 train rows (clean + project-augmented) + 3,780 noisy + 7,560 domain-augmented (2 per train row) |
| Clean validation accuracy | 0.9506 (20 errors / 405) |
| Clean test accuracy | 0.9383 (25 errors / 405) |
| Verdict | usable on device; less overconfident than the previous model, but still confident (mean max prob 0.971) |

This revision fixes the real-hardware failure where the previous model
misclassified a real microphone capture (`demo/mic_capture.wav`) as
`music 0.999` even though the MATLAB pipeline classified the same speech
correctly. The deployment extractor now uses **active-frame gating**, the
training data gets **microphone/room/channel domain augmentation**, and the MLP
uses L2 plus clean-validation early stopping. The real capture now predicts
`speech 0.977` (unchanged when the initial ~1 s room tone is skipped or a
200 Hz high-pass is applied).

The earlier pitch-scaling bug (extra `/32768`) and stereo-capture bug
(`RECORD_STEREO_PAIRS = 1`) remain fixed.

## 2. Training data and features

Same dataset split as the project: speech/music/noise, grouped split (folds
for UrbanSound8K, track for GTZAN, speaker for LibriSpeech). The 3,780 train
rows are the clean training clips plus their project-augmented copies. Each
training row contributes:

- itself (3,780 rows),
- one noisy copy (random noise model, SNR uniform in [-5, 20] dB, seed
  `cfg.seed + row`, 3,780 rows),
- two synthetic microphone/room/channel copies (`deploy_domain_augment.m`,
  seeds from `cfg.deploy_dom_aug_seed_base/step`, 7,560 rows): leading and
  trailing room tone, coloured ambient noise, mild/severe low-pass or
  band-pass channel, low-frequency tilt, mild reverb, and random clip offset.

Validation and test rows stay clean and are never augmented. Standardization
uses train rows only (`mu`, `sigma`). Early stopping monitors the clean
validation split; the test split is only reported, never used to train or pick
the model.

Features are computed by `deploy_features.m`, the twin of the firmware:
int16 capture -> mean removal + peak normalization to [-1, 1] -> causal
forward-only 4-section Butterworth band-pass (80-7000 Hz) -> 298 frames of
MFCC c1..c13, delta-MFCC, ZCR, RMS, log energy, spectral centroid -> 297 pitch
frames (autocorrelation, 60-500 Hz) -> **active-frame gate** keeping frames
within 20 dB of the loudest frame (at least 5 frames, otherwise loudest frame)
-> mean/std over active frames; delta-MFCC and pitch are computed on the full
stream and then aggregated on active frames / active pitch frames.

## 3. Results (causal, active-gated deployment features)

Clean test confusion matrix (rows = true, columns = predicted speech / music /
noise):

| true \ pred | speech | music | noise |
|---|---|---|---|
| speech | 133 | 2 | 0 |
| music | 6 | 124 | 5 |
| noise | 3 | 9 | 123 |

Per-class test recall: speech 0.9852, music 0.9185, noise 0.9111. Per-class
precision: speech 0.9366, music 0.9185, noise 0.9609. Mean maximum predicted
probability on test is 0.9708; 81.2% of test predictions are > 0.99 and 88.6%
are > 0.95 (previous model: mean 0.9987, 98.3% > 0.99).

Noise robustness of the exported model (gaussian added to clean test clips,
full causal active-gated pipeline):

| Condition | Accuracy |
|---|---|
| clean validation | 0.9506 |
| clean test | 0.9383 |
| gaussian 20 dB | 0.9358 |
| gaussian 10 dB | 0.9383 |
| gaussian 5 dB | 0.9432 |
| gaussian 0 dB | 0.9210 |
| gaussian -5 dB | 0.8519 |

These numbers match `results/tables/az3166_deploy_accuracy.csv`.

Synthetic microphone/channel robustness on the clean test split (same 405
clips, full gated pipeline):

| Condition | Accuracy |
|---|---|
| clean | 0.9383 |
| low-pass 2500 Hz | 0.9185 |
| low-pass 1500 Hz | 0.9235 |
| low-pass 800 Hz | 0.9309 |
| low-pass 500 Hz | 0.9012 |
| band-pass 300-3400 Hz | 0.7975 |
| 0.3 s leading silence | 0.9284 |
| 1.0 s leading silence | 0.9481 |
| gaussian 10 dB | 0.9383 |
| two domain-augmented copies per clip | 0.8716 |

Real microphone capture check (`demo/mic_capture.wav`, 3.00 s, speech):

| Variant | Prediction |
|---|---|
| full clip | speech [0.977, 0.022, 0.001] |
| skip first 0.8 s | speech [0.977, 0.022, 0.001] |
| skip first 1.0 s | speech [0.983, 0.016, 0.000] |
| 200 Hz high-pass | speech [0.984, 0.016, 0.000] |

The old ungated model predicted `music 1.000` on the full capture and was
sensitive to the leading room tone/low-frequency channel response.

## 4. Capture duration (3 s kept; 5 s rejected)

Duration sweep with the production gated model on the clean test split:

| Capture length | Test accuracy |
|---|---|
| 1.5 s | 0.9383 |
| 2.0 s | 0.9481 |
| 2.5 s | 0.9481 |
| 3.0 s | 0.9383 |

A 5 s whole-clip capture would need a 160 KB int16 buffer (64 KB more than the
current 96 KB) and would push full firmware RAM from 225,244 B (85.9%) to
about 289 KB, exceeding the 256 KB SRAM by ~27 KB; 7 s would exceed it by
~91 KB. Since active-frame gating already removes leading room tone and the
measured duration gain is within noise, 3 s is kept.

## 5. C / MATLAB consistency

- `model_weights.h` matches `model_az3166_deploy.mat` arrays to float32
  rounding (max |P_net - P_manual| 6.7e-16, max |P_net - P_float32| 5.7e-7).
- Header accuracy comment: val 0.9506, test 0.9383, 15,120 rows, seed 42.
- Host parity harness (`deploy/az3166/test_host/run_parity.sh`) passes 5/5
  demo clips after regenerating `make_parity_fixtures`; max probability
  difference 3.6e-6, max feature difference 0.0167 on spectral centroid
  (~2e-5 relative). Tolerance is `1e-3 + 1e-4*|m|`.
- Extra real-mic check: MATLAB and C both predict `speech` and probabilities
  agree to 1.8e-6; one MFCC-std feature differs by 0.0024 (3.3e-4 relative),
  attributed to float32-vs-double accumulation on this clip.
- `az_features.c` and `deploy_features.m` share the two-pass gate: pass 1
  computes frame log10 energies and the active mask, pass 2 computes features
  and accumulates Welford statistics only on active frames.

## 6. Remaining issues

- Speech/music/noise still come from different source datasets, so part of
  the accuracy comes from recording conditions, not only sound type (see
  project `STATUS.md` warning). Domain augmentation and gating reduce this
  dependence but cannot remove it.
- The model is still confident (mean max probability 0.971) and slightly
  overfit in the strict sense; L2 and early stopping reduced overconfidence
  compared with the previous 0.9987 mean confidence.
- Strong band-limiting (300-3400 Hz) drops test accuracy to 0.7975, though
  normal low-pass channel responses stay above 0.90.
- The firmware was built with PlatformIO (RAM 85.9%, flash 25.3%) and the C
  pipeline passed host parity, but it was not flashed/run on physical AZ3166
  hardware in this environment; `demo/mic_capture.wav` is the only real
  microphone capture available.
- Features narrower/more expensive than needed on device: delta-MFCC means
  contribute little; pitch computation adds cost but is useful.
