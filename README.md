# Audio Classification — Speech / Music / Noise

Signals and Systems Lab project (Fall 2026). A MATLAB pipeline that classifies
3-second audio clips as **speech**, **music** or **noise**. It uses spectral
features (MFCC, ZCR, RMS, frame energy, spectral centroid, pitch) and a neural
network, with an SVM baseline for comparison.

`DECISIONS.md` is the single source of truth for the project. `CHECKLIST.md`
lists the sprint tasks and tests. `STATUS.md` is the hand-over note.

## Requirements

- **MATLAB R2024b** (the release used for all results). Run `ver` to check.
- **Signal Processing Toolbox** — required: `resample`, `butter`, `tf2sos`,
  `sosfilt`, `freqz`.
- **Deep Learning Toolbox** — required on this machine for `patternnet` and
  `train`, the MLP fallback.
- Base MATLAB for everything else (FFT, DCT, linear algebra, tables, plots).

### Statistics and Machine Learning Toolbox: NOT available

The development machine does **not** have the Statistics and Machine Learning
Toolbox, although a license exists (`toolbox/stats` is absent; `fitcecoc`,
`fitcnet`, `pdist2`, `kstest2`, `gamrnd`, `datasample` and `normpdf` are
undefined). The project therefore uses documented fallbacks:

| Planned function | Fallback used here |
|---|---|
| `fitcecoc` (SVM) | kernel least-squares SVM (`train_models.m`), one ridge solve per class |
| `fitcnet` (MLP) | `patternnet([64 32])` from the Deep Learning Toolbox |
| `gamrnd` (Nakagami) | exact gamma special cases for m = 0.5, 1, 2 (`noise_models.m`) |
| `kstest2` | hand-written two-sample Kolmogorov-Smirnov statistic (test only) |
| `pdist2` | squared distances computed with matrix algebra |

`train_models.m` checks for `fitcecoc` and `fitcnet` at run time and switches
back to them automatically if the toolbox is installed.

The **Audio Toolbox** (`mfcc`, `pitch`, `shiftPitch`) is optional and is only
used as a cross-check. It is absent, so the MATLAB `pitch` comparison is
skipped; core code does not need it.

## How to run

Run `startup` once per MATLAB session (or `run(fullfile('<project>', 'startup.m'))`).
It adds `config.m`, `src/`, `scripts/`, `tests/` and `demo/` to the path.

Full pipeline, in order:

```matlab
startup
s01_build_dataset        % data/labels.csv + 3 s clips (data/processed/clips)
s02_extract_features     % data/features.mat (4590 x 63)
s03_train                % models/classifier.mat (MLP) + model_svm.mat
s04_evaluate             % clean test metrics, confusion matrices
s05_noise_robustness     % accuracy vs SNR, filter on/off (takes ~20 min)
exp_bandlimit            % 4 kHz band-limit experiment
```

Quick smoke test of the whole chain (about 20 clips per class, a few minutes):

```matlab
run_all
```

`run_all` writes to `tiny/` and does **not** overwrite the real
`data/labels.csv`, `data/features.mat`, `models/` or `results/`.

Classify one file (any sample rate, mono or stereo):

```matlab
[label, conf] = classify_audio('demo/samples/speech_test_1.wav')
```

Demo samples in `demo/samples/` come only from the test split: speech, music
and noise clips, two with added 10 dB Gaussian noise. A self-recorded clip can
be added by a teammate.

Tests (one folder per sprint):

```matlab
run_sprint(1)
run_sprint(2)
run_sprint(3)
```

## Expected outputs

| Path | Content |
|---|---|
| `data/labels.csv` | 4590 rows: 2700 clean clips + 1890 augmented training copies |
| `data/features.mat` | X 4590 x 63, plus y, split, source_file, filepath, aug, feature_names |
| `models/classifier.mat` | saved **MLP** (the required neural network) |
| `models/model_svm.mat` | SVM baseline |
| `models/model_mlp.mat` | same MLP, used by `s04` |
| `results/tables/clean_metrics.csv` | per-class precision, recall, F1 for both models |
| `results/tables/model_selection.csv` | validation accuracy for both models |
| `results/tables/noise_robustness.csv` | 50 rows: model, m, snr_db, use_filter, accuracy |
| `results/tables/bandlimit_4k.csv` | clean vs 4 kHz accuracy |
| `results/tables/pitch_comparison.csv` | autocorrelation vs cepstrum |
| `results/tables/ablation.csv` | feature-block ablation on validation |
| `results/figures/` | confusion matrices, accuracy vs SNR, pitch figures |
| `tiny/` | outputs of the `run_all` smoke test (gitignored) |

## Results (from `results/tables/`)

Clean test split, 405 clips (135 per class):

| Model | Validation | Test accuracy |
|---|---|---|
| MLP (saved classifier) | 0.9679 | **0.9778** |
| SVM baseline | 0.9728 | 0.9630 |

Pitch, mean error on 100-440 Hz tones:

| Method | 20 dB | 10 dB | 0 dB |
|---|---|---|---|
| Autocorrelation (primary) | 0.10% | 0.11% | 0.11% |
| Cepstrum (comparison) | 0.42% | 0.52% | 0.90% |

Ablation (validation, SVM): all features 0.9728, without pitch 0.9358, without
MFCC 0.9259, without MFCC and pitch 0.8914.

Noise robustness (test split, features recomputed after noise):

| Condition | 20 dB | 10 dB | 5 dB | 0 dB | -5 dB |
|---|---|---|---|---|---|
| filter off (any noise model) | 0.70-0.72 | 0.56-0.57 | 0.42-0.43 | 0.34 | 0.33 |
| filter on (any noise model) | 0.87-0.88 | 0.56-0.58 | 0.41-0.42 | 0.33-0.34 | 0.33 |

Only the 20 dB, filter-on conditions stay above the 0.75 gate. At 0 dB and
below the model predicts almost every clip as noise, which is the dominant
sound at that SNR.

4 kHz band-limit experiment: clean 0.9778, band-limited to 4 kHz 0.9210
(-5.7 points). The classifier is not purely relying on recording bandwidth,
but some of the accuracy comes from the wider spectrum of the music and noise
recordings.

## Folder map

```
config.m        every tunable parameter (no magic numbers elsewhere)
data/           raw/ (gitignored), processed/ (gitignored), labels.csv, features.mat
src/            load_audio, filters, MFCC, pitch, features, noise, models
scripts/        s01..s05, experiments, run_all
demo/           classify_audio.m and sample clips
models/         saved classifier and baseline
tests/          sprint1..3 unit tests, helpers, golden vectors
results/        figures and tables for the report
docs/           theory notes
report/         report sources
```

## Notes and limitations

- Speech is classified perfectly on the clean test split (135/135). The three
  classes come from three different datasets, so part of the accuracy may come
  from recording conditions (bandwidth, loudness, noise floor), not only the
  sound type. The 4 kHz experiment and the ablation both point this way.
- The MLP is the saved classifier because the assignment requires a neural
  network. Validation slightly favoured the SVM (0.9728 vs 0.9679); the test
  split was not used to choose.
- Sprint 1 golden features need human review; [HUMAN] items (report, theory
  notes, viva, self-recorded demo clip, packaging) are not done by the agent.
