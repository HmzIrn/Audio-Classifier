# DECISIONS.md — Audio Classification (Signals and Systems Lab, Fall 2026)

Single source of truth for every local agent and teammate. If code and this file disagree, this file wins.
To change a decision: edit it here, add a row to the **Change log** at the bottom, then update code and tests.

- Task: classify audio into **speech / music / noise** (MATLAB, pitch + MFCC features, neural network).
- Deadline: **15 Dec 2026**, no late submissions. Hard copy report + zip (code, report, model) on LMS.
- Marks: task 50, report 20, individual viva 30. **Every member must be able to explain every file.** Prefer simple, readable code over clever code.

---

## 1. Agent operating rules

1. MATLAB only. No Python, no Kaggle training, no external services.
2. All tunable numbers live in `config.m`. No magic numbers elsewhere.
3. **Features are computed in exactly one place: `src/extract_features.m`.** Training, evaluation, noise tests and the demo all call it. Never reimplement it.
4. Do not download data. The user downloads Kaggle datasets into `data/raw/` (see section 3). If a path or folder structure differs from section 3, adapt `config.m` and the dataset builder, then record the real structure under "Dataset notes" below.
5. Never commit `data/raw/` or `data/processed/`. Commit `labels.csv`, `features.mat` only if under 50 MB, and `models/`.
6. Each sprint ends only when `runtests('tests/sprintN')` passes with zero failures. Do not start sprint N+1 before then.
7. Do not weaken a test to make it pass. If a test is wrong, fix it and log the reason in the Change log.
8. Use `rng(config.seed)` at the start of every script. Results must be reproducible.
9. Keep course alignment: explanations in code comments and the README should be phrased with course concepts (sampling, LTI systems, Fourier transform/spectrum, frequency response, filtering). The instructor is strict; extra theory beyond the course must be minimal, and each extra method (MFCC, pitch, Rayleigh/Nakagami) gets a short plain-language explanation in `docs/theory_notes.md`.
10. Toolboxes: Signal Processing Toolbox and Statistics and Machine Learning Toolbox are required. Audio Toolbox (`mfcc`, `pitch`, `shiftPitch`) is optional and only used as a cross-check or fallback; core code must not depend on it. Record the MATLAB version in the README.

---

## 2. Fixed pipeline contract

Order of operations for every clip, in training, evaluation, noise tests and demo:

```
read -> mono -> resample to fs -> fix length -> zero-mean + peak normalize
     -> [augment: TRAIN ONLY] -> [add noise: ROBUSTNESS TESTS ONLY]
     -> [band-pass filter: if config.use_filter] -> features (63) -> standardize -> classifier
```

| Item | Decision |
|---|---|
| Sample rate `fs` | 16000 Hz |
| Channels | mono (average channels) |
| Clip length | 3.0 s = 48000 samples exactly. Longer: take a segment (see segmentation). Shorter: see speech rule below |
| Normalization | subtract mean, divide by max abs (peak = 1). Silent clip: leave as zeros, never NaN |
| Frame / hop | 25 ms / 10 ms = 400 / 160 samples, Hamming window |
| FFT size | 512 |
| Mel bands | 40 triangular filters, 0 Hz to fs/2, mel = 2595*log10(1+f/700) |
| MFCC | 13 coefficients, c1..c13 (c0 dropped), DCT-II of log mel energies (natural log, +eps) |
| Band-pass filter | Butterworth order 4, passband 80 Hz to 7000 Hz, built with `butter` and converted to second-order sections, applied zero-phase as a forward-backward `sosfilt` with reflection padding (`filtfilt` expects transfer-function vectors, not an SOS matrix; the earlier 426 gain was a bad call, not instability) |
| Random seed | 42 |
| Class labels, fixed order | `{'speech','music','noise'}` |

### Feature vector, fixed order, length `N_FEATURES = 63`

| Index | Content |
|---|---|
| 1-13 | MFCC mean (c1..c13) |
| 14-26 | MFCC std |
| 27-39 | delta-MFCC mean (regression window +/-2 frames) |
| 40-52 | delta-MFCC std |
| 53-54 | ZCR mean, std (crossings per sample, per frame) |
| 55-56 | RMS mean, std |
| 57-58 | log frame energy mean, std (log10(sum(x^2)+eps)) |
| 59-60 | spectral centroid mean, std (Hz) |
| 61-63 | pitch f0 mean over voiced frames (Hz, 0 if none), f0 std over voiced frames, voiced ratio |

### Pitch
- Primary: autocorrelation method, frame 40 ms (640 samples), hop 10 ms, search 60 to 500 Hz.
- Voicing rule: frame is voiced if the normalized autocorrelation peak (divided by lag-0 value) is >= 0.30 and frame RMS is above 0.01.
- Second method for comparison in the report: cepstrum method, same frame and range.
- Pitch shifting (required by the brief): resample-based shift plus time-stretch back to the original length (phase-vocoder style via `stft`/`istft`, or `shiftPitch` if available). Documented in the report with a before/after spectrum.
- Reference check only (not a gate): MATLAB `pitch` if Audio Toolbox is present.

---

## 3. Data decisions

Datasets are downloaded from Kaggle by the user. Other public datasets are allowed by the course.

| Class | Source | Notes |
|---|---|---|
| noise | UrbanSound8K | Exclude `street_music` and `children_playing` from noise. Keep the other 8 classes |
| music | GTZAN (Kaggle: music genre classification) | 30 s tracks, split into 3 s segments |
| speech | One Kaggle speech set: Speech Commands, LibriSpeech or Common Voice | Agent picks what the user has downloaded and records it below |

Actual layout (verified 2026-12-11; these are the paths used in `config.m`):
```
data/raw/Urban8KSounds/fold1..fold10/*.wav, UrbanSound8K.csv
data/raw/GTZAN/genres_original/<genre>/*.wav
data/raw/LibriSpeech/dev-clean/<speaker>/<chapter>/*.flac
```
See "Dataset notes" below for counts, formats and known bad files.

Rules:
- **Subset size:** at most 900 clips (3 s segments) per class, balanced across classes: use `n_per_class = min(available, 900)` for all classes.
- **Segmentation:** done *after* assigning a source file to a split. All segments of one source file stay in the same split (prevents leakage).
- **Short clips (< 3 s):** use the seeded `rng` to concatenate random clips until 3.0 s is reached. Speech clips must come from the *same split*. Noise clips must come from the *same class and same fold*, so the fold-based split is preserved. Never zero-pad more than 25% of a clip. Clips of 3 s or more are segmented as usual.
- **Splits:** noise (UrbanSound8K) uses folds: train 1-7, validation 8-9, test 10. Music (GTZAN) uses a seeded **file-level** random split 70/15/15, so all segments of a track stay together. Speech (LibriSpeech) uses a seeded **speaker-level** random split 70/15/15: shuffle whole speakers (about 28/6/6 of the 40 speakers) and keep all utterances of one speaker in one split. Result: roughly 70/15/15 per class.
- **No leakage:** no source file and no speech speaker may appear in more than one split.
- **Augmentation (train only):** one augmented copy per training clip, each with random gain in +/-6 dB, circular time shift up to +/-0.5 s, and pitch shift in +/-2 semitones. Validation and test are never augmented.
- `labels.csv` columns: `filepath, source_file, class, split, segment_start_s, aug` (aug = 0/1, 1 only in train). For a clip built by concatenation, `source_file` is a semicolon-separated list of all source filenames, so the leakage check can inspect every part.
- `features.mat` contents: `X` (N x 63), `y` (categorical, order above), `split`, `source_file`, `filepath`, `aug`, `feature_names`, `config_snapshot`.

### Dataset notes (verified in `data/raw/` on 2026-12-11)
- Speech dataset chosen: **LibriSpeech dev-clean** (FLAC, 16 kHz mono). This is the dev-clean subset, not the full LibriSpeech corpus.
- Actual folder structure found (each dataset sits in its own top-level folder):
  ```
  data/raw/Urban8KSounds/fold1..fold10/*.wav
  data/raw/Urban8KSounds/UrbanSound8K.csv
  data/raw/GTZAN/genres_original/<genre>/*.wav
  data/raw/GTZAN/images_original/<genre>/*.png      (unused)
  data/raw/LibriSpeech/dev-clean/<speaker>/<chapter>/*.flac
  ```
- **UrbanSound8K**
  - 8732 WAV files, and the CSV has 8732 data rows. Clips per fold: fold1 873, fold2 888, fold3 925, fold4 990, fold5 936, fold6 823, fold7 838, fold8 806, fold9 816, fold10 837.
  - CSV header: `slice_file_name,fsID,start,end,salience,fold,classID,class`.
  - Per-class counts (all 10 classes): air_conditioner 1000, car_horn 429, children_playing 1000, dog_bark 1000, drilling 1000, engine_idling 1000, gun_shot 374, jackhammer 1000, siren 929, street_music 1000.
  - After excluding `street_music` and `children_playing` as decided above, **6732 usable source clips** remain, enough for the 900-per-class cap.
  - Audio is not uniform: header checks found sample rates from 8 kHz to 192 kHz and both mono and stereo, with durations 0.050 s to 4.037 s (median 4.000 s). No header-read failures. `load_audio` must resample and downmix every clip.
- **GTZAN**
  - 1000 WAV files, exactly 100 per genre (blues, classical, country, disco, hiphop, jazz, metal, pop, reggae, rock).
  - Readable files are 22050 Hz; durations 29.932 s to 30.649 s (median 30.013 s).
  - **One unreadable file: `GTZAN/genres_original/jazz/jazz.00054.wav`** (`audioread` reports "The file type is not supported"). The dataset builder must skip it. All other 999 files loaded.
  - `images_original/` contains 999 PNG spectrogram images; not used by this project.
- **LibriSpeech dev-clean**
  - 2703 FLAC files in 40 speaker folders and 97 chapter folders; all 16 kHz mono. All 2703 files passed the header check.
  - Random sample of 200 files (seed 42): duration min/median/max = 1.535 s / 6.325 s / 26.900 s. All 200 decoded with `audioread`.
  - Many utterances are shorter than 3 s, so the "concatenate clips from the same split" rule is required; utterances longer than 3 s are trimmed to a 3 s segment.
- Cap check: all three classes support `n_per_class = 900` (noise 6732 source clips; music 1000 tracks that split into about 10 segments each; speech 2703 utterances).
- **Sprint 1 final counts** (clean clips; augmented copies are extra and only in train):

| class | train | val | test | total |
|---|---|---|---|---|
| speech | 630 | 135 | 135 | 900 |
| music | 630 | 135 | 135 | 900 |
| noise | 630 | 135 | 135 | 900 |

`labels.csv` has **4590 rows**: 2700 clean clips plus 1890 augmented training copies (one per train clean clip).
- **Concatenation:** 25 speech clean clips and **140 noise clean clips** were joined from several short source files (same split, and for noise same class + same fold). Music never needed concatenation because every track is about 30 s.
- **Speech speakers:** 28 in train, 6 in validation, 6 in test; no speaker appears in more than one split. Noise folds: train 1-7, validation 8-9, test 10 as decided.
- **Runtime:** `scripts/s02_extract_features.m` took 116 s for 4590 clips on the development machine (serial loop; `parfor` is used automatically when the Parallel Computing Toolbox is available).

---

## 4. Model decisions

- Baseline: multiclass SVM, `fitcecoc` with RBF kernel templates, standardized inputs. If the Statistics and Machine Learning Toolbox is not installed (so `fitcecoc` is missing), use a kernel least-squares SVM: one ridge solve per class with an RBF kernel matrix. It is the same RBF decision function in a simpler training form and needs no extra toolbox.
- Main model: MLP, `fitcnet`, `LayerSizes = [64 32]`, ReLU, standardized inputs. If `fitcnet` is unavailable, use `patternnet([64 32])` from the Deep Learning Toolbox. The fallback keeps the patternnet default `tansig` hidden layers because `poslin` with `trainscg` stalled at about 0.68 validation accuracy.
- Standardization: mean and std computed on **train rows only**, stored inside the saved model struct.
- Model struct saved to `models/classifier.mat`: `mdl, mu, sigma, classes, config_snapshot, version`. The saved classifier is the **MLP** because the assignment brief requires a neural network; the SVM is kept as the baseline in `models/model_svm.mat`. Validation accuracy is still reported for both models and is not used to pick the saved file.
- Confidence for demo: classifier posterior or softmax score, clipped to [0, 1].
- Targets (not fudged, reported honestly): clean test accuracy **hard gate 0.75, target >= 0.85**. If below the gate, log the diagnosis in the Change log before continuing.
- Metrics reported: accuracy, confusion matrix, per-class precision, recall, F1.

---

## 5. Noise robustness decisions

Evaluate on the **test split only**, features recomputed after noise is added.

- SNR levels: 20, 10, 5, 0, -5 dB, with SNR_dB = 10*log10(Psignal/Pnoise), measured over the whole clip after normalization.
- Noise models (all unit-variance generators, then scaled to hit the target SNR):
  1. `gaussian`: `randn`.
  2. `rayleigh`: additive noise `n[t] = r[t] * s[t]`, where `r` is Rayleigh distributed (scale 1) and `s` is an independent random sign `+/-1`.
  3. `nakagami`: same construction, `r` ~ Nakagami(m, Omega=1), with m in {0.5, 1, 2}. Generate via `r = sqrt(gamrnd(m, 1/m, ...))`. Nakagami with m = 1 must statistically match Rayleigh with E[r^2] = 1 (sanity check in tests; Rayleigh scale is then `sqrt(1/2)`).
  4. Optional extra (only if time remains, label clearly in report): multiplicative block-fading `y = h*x + gaussian noise`, with `h` Rayleigh per 20 ms block. The brief is ambiguous about "noise models", so the report states both interpretations and which one was used.
- Conditions compared: filter on vs off. If time allows, augmentation on vs off.
- Output: table `results/tables/noise_robustness.csv` with columns `model, m, snr_db, use_filter, accuracy` and one figure of accuracy vs SNR per noise model.

---

## 6. Repo layout (fixed)

```
audio-classification/
├── README.md
├── DECISIONS.md
├── CHECKLIST.md
├── config.m
├── data/            raw/ (gitignored), processed/ (gitignored), labels.csv, features.mat
├── src/
│   ├── load_audio.m  design_filters.m  apply_bandpass.m  augment.m
│   ├── mfcc_custom.m  frame_features.m  extract_features.m
│   ├── pitch_autocorr.m  pitch_cepstrum.m  pitch_shift.m
│   ├── noise_models.m  add_noise.m
│   └── train_models.m  predict_clip.m  metrics.m
├── scripts/         s01_build_dataset.m  s02_extract_features.m  s03_train.m
│                    s04_evaluate.m  s05_noise_robustness.m  run_all.m
├── demo/            classify_audio.m  samples/
├── models/          classifier.mat
├── tests/           sprint1/  sprint2/  sprint3/  helpers/  golden/
├── results/         figures/  tables/
├── docs/            theory_notes.md
└── report/
```

Function signatures (do not change without a Change log entry):
```matlab
cfg = config()
[x, fs] = load_audio(path, cfg)                              % mono, fs, 48000 samples, normalized
f      = extract_features(x, cfg)                            % 1 x 63, applies filter if cfg.use_filter
y_n    = add_noise(x, snr_db, model, m, cfg)                 % model in {'gaussian','rayleigh','nakagami'}
[label, conf] = predict_clip(x, modelStruct, cfg)
[label, conf] = classify_audio(filepath)                     % demo wrapper
```

---

## 7. Change log

| Date | Decision changed | Reason | By |
|---|---|---|---|
| 2026-12-10 | Initial version | Project kickoff | team |
| 2026-12-10 | Sprint 0 bootstrap: no data was present in `data/raw/`; `config.m` uses the expected section 3 layout and paths are still unverified | The [HUMAN] Kaggle download had not happened when the agent inspected the repo; no data was downloaded by the agent | agent |
| 2026-12-11 | UrbanSound8K paths changed: `data/raw/urbansound8k/audio/...` -> `data/raw/Urban8KSounds/fold1..fold10/...`, and `.../metadata/UrbanSound8K.csv` -> `.../UrbanSound8K.csv` | Actual Kaggle extraction keeps the folds and the CSV at the dataset root; there is no `audio/` or `metadata/` subfolder | agent |
| 2026-12-11 | GTZAN paths changed: `data/raw/gtzan` -> `data/raw/GTZAN` | The extracted folder name is uppercase | agent |
| 2026-12-11 | Speech dataset chosen as LibriSpeech dev-clean; `data/raw/speech` -> `data/raw/LibriSpeech/dev-clean`; added `cfg.librispeech_dir` | This is the speech dataset the user downloaded; dev-clean is the chosen subset | agent |
| 2026-12-11 | Dataset notes filled with verified counts and sample rates; section 3 layout block updated from expected to actual paths; recorded the unreadable GTZAN file `jazz.00054.wav` | Sprint 0 data verification | agent |
| 2026-12-11 | Short noise clips (< 3 s) are now concatenated from random clips of the same class and same fold, seeded, until 3.0 s; the 25% zero-pad limit applies | UrbanSound8K clips are 0.05-4.04 s, so many are too short to fill a 3 s segment alone; same fold keeps the split intact | agent |
| 2026-12-11 | LibriSpeech split changed from file-level to speaker-level (whole speakers shuffled 70/15/15, about 28/6/6 of 40); music stays file-level | Prevent speaker leakage between train, validation and test | agent |
| 2026-12-11 | `labels.csv` `source_file` for a concatenated clip is a semicolon-separated list of every source filename; `test_labels_split.m` checks each part for leakage. `features.mat` also stores `filepath` and `config_snapshot` | Concatenated noise and speech clips have several sources; one filename would hide provenance and make the leakage test incomplete | agent |
| 2026-12-11 | Band-pass stays zero-phase but is applied with a forward-backward `sosfilt` plus reflection padding instead of `filtfilt` | Diagnosis corrected: `filtfilt` was not numerically unstable. The observed RMS gain of 426 came from calling `filtfilt(sos, g, x)`, which passes an SOS matrix as numerator `b` and the scalar gain as denominator `a`; `filtfilt` expects transfer-function vectors. `g * sosfilt(sos, x)` forward-backward gives unit passband gain. The padded `sosfilt` remains the implementation because it uses the stable SOS form directly | agent |
| 2026-12-11 | `pitch_shift` is finalized as a phase vocoder (resample by `2^(n/12)`, then STFT phase-propagation stretch back to the original length); the overlap-add stub is removed | The overlap-add version missed the +7 semitone tolerance (3.45% and 6% round-trip error). The phase vocoder measured 0.04% and 0.11% and keeps the length exact. DECISIONS section 2 already allows a phase-vocoder style stretch | agent |
| 2026-12-11 | Cepstrum pitch keeps only quefrency candidates that are also normalized-autocorrelation local maxima above the voicing threshold; both pitch methods mark a pure tone above 500 Hz unvoiced | A single pure sine has a smooth log spectrum, so its cepstrum has no sharp period peak; the old search reported 62.5 Hz for a 440 Hz tone. A 600 Hz sine also repeats every second/third period, so the autocorrelation alone would report 300 Hz. The guard detects that the frame's energy is one spectral line above `f0_max_hz` and returns unvoiced instead of a subharmonic | agent |
| 2026-12-11 | Statistics and Machine Learning Toolbox is not installed on the development machine, so the SVM baseline falls back to a kernel least-squares SVM and the MLP falls back to `patternnet`; `train_models` still prefers `fitcecoc`/`fitcnet` when present | `ver` lists no Statistics toolbox (`toolbox/stats` is absent), and `fitcecoc`, `fitcnet`, `pdist2`, `kstest2` and `gamrnd` are undefined, although a license exists. The fallbacks keep the pipeline reproducible without the toolbox; installing it makes the code switch back automatically | agent |
| 2026-12-11 | The `patternnet` fallback keeps its default `tansig` hidden layers instead of `poslin` (ReLU), and uses 1000 `trainscg` epochs | With `poslin` the fallback MLP reached only 0.679 validation accuracy; the default `tansig` reached 0.968. `fitcnet` with ReLU is still preferred when the Statistics toolbox is present | agent |
| 2026-12-11 | `models/classifier.mat` is now the **MLP**; the SVM is kept as the baseline in `models/model_svm.mat`; `s03_train` saves the MLP regardless of the validation winner | The project brief requires a neural network. The validation difference was 0.5 points (SVM 0.9728, MLP 0.9679), so this is a requirement decision, not a claim that the MLP is the better model. Test accuracy was not used to choose | agent |
| 2026-12-11 | Sprint 3 code and tests use only base MATLAB, Signal Processing Toolbox and Deep Learning Toolbox. `gamrnd`, `kstest2`, `pdist2`, `datasample`, `randsample`, `normpdf` and other Statistics toolbox functions are not used anywhere in Sprint 3 | The Statistics and Machine Learning Toolbox is not installed on the development machine (`ver` confirms; the functions are undefined). The Nakagami cases are generated by their exact gamma special cases, and the KS test is a hand-written two-sample statistic | agent |
| 2026-12-11 | Nakagami m = 0.5 uses `randn.^2` for gamma, not `0.5*randn.^2` | Gamma(shape 1/2, scale 2) equals Z^2 and has E[g] = 1. A 0.5 factor would give E[g] = 0.5, halve the noise power and break the Omega = 1 rule that every generator is unit variance. The other cases match the brief: m = 1 gives `-log(rand)` and m = 2 gives `0.5*(-log(rand) - log(rand))` | agent |
| 2026-12-11 | Sprint 1 test `testPitchEntriesAreZeroForNow` is replaced by `testPitchEntriesAreFinite` (finite, positive f0, voiced ratio > 0.5 on the golden clip); the golden vector is regenerated and the old one is kept as `tests/golden/golden_features_sprint1.mat` | Sprint 2 fills entries 61-63, so the Sprint 1 zero assertion is no longer valid. Entries 1-60 of the regenerated vector match the old vector to better than 1e-9, so no other feature changed. The new golden file needs human review | agent |
| 2026-12-11 | Optional extension: clean test accuracy of the saved MLP with the band-pass OFF is measured with no noise and no retraining, and stored as one extra row (`model = clean_no_filter`, `snr_db = Inf`, `use_filter = 0`) in `results/tables/noise_robustness_with_clean.csv`. The Sprint 3 tables are unchanged | The report must separate the train/test feature mismatch from the effect of noise. Clean filter on = 0.9778, clean filter off = 0.9160, so most of the filter-off drop already happens without noise. The row is written next to the existing 50 rows, not inside them | agent |
| 2026-12-11 | Optional extension: `models/model_mlp_noiseaug.mat` is an MLP trained on the TRAIN rows plus one noisy copy per row. This is a clearly labelled EXTRA, not the pipeline default: section 2 says noise is added only when the robustness table is computed. Noise model, Nakagami m and SNR (uniform in [-5, 20] dB) are drawn with `rng(cfg.seed)`. Validation and test rows never get a noisy copy, and nothing is chosen on the test split | A noise-augmented model is the natural next improvement after the poor robustness result. Keeping the clean model untouched and labelling the extra keeps the original contract and the Sprint 3 results valid. Clean test accuracy falls from 0.9778 to 0.9654 (a 1.2 point cost), while -5 dB accuracy rises from 0.333 to 0.847 | agent |
| 2026-12-11 | Optional extension: the noise-augmented model is evaluated on the same test conditions with the band-pass ON only (25 rows) in `results/tables/noise_robustness_noiseaug.csv`, with `results/figures/accuracy_vs_snr_noiseaug.png` comparing both models. `scripts/plot_noiseaug_compare.m` can rebuild the figure from the saved tables in seconds | With the band-pass ON the clean model is only acceptable at 20 dB, so the filter-off half of the full grid adds run time without adding a new conclusion. The comparison figure uses the mean over the 5 noise models and marks both clean accuracies | agent |
| 2026-12-22 | AZ3166 deployment features use active-frame gating: keep frames whose log10 energy is within `cfg.active_gate_db = 20` of the loudest frame (fallback to loudest frame if fewer than `cfg.active_min_frames = 5`). Delta-MFCC and pitch are still computed on the full stream and then aggregated on active frames. Implemented as matching two-pass logic in `deploy/matlab/deploy_features.m` and `deploy/az3166/src/az_features.c` | The old ungated causal model misclassified the real microphone capture `demo/mic_capture.wav` as `music 0.999`; its leading ~1 s room tone and low-frequency channel response dominated the clip statistics. Gating makes the model robust to silence/leading room tone and channel colouration while retaining exact C/MATLAB parity | agent |
| 2026-12-22 | Deployment training uses microphone/room/channel domain augmentation (`deploy/matlab/deploy_domain_augment.m`, `cfg.deploy_dom_aug_copies = 2` per train row), L2 `cfg.mlp_l2_lambda = 1e-4`, and early stopping on the clean validation split (`cfg.mlp_max_fail = 20`). Training set is 15,120 rows; validation/test stay clean and standardization is train-only | The three source corpora differ in recording conditions, and real AZ3166 microphone colouration is a domain shift. Augmentation plus regularization gives less overconfident predictions and robust real-mic behaviour (speech 0.977) at a small clean-test cost (0.9383 vs 0.9531) | agent |
| 2026-12-22 | Keep the AZ3166 capture at 3 s; reject 5 s / 7 s whole-clip capture | Production-model duration sweep on test: 1.5/2.0/2.5/3.0 s = 0.9383/0.9481/0.9481/0.9383 (no material gain). A 5 s int16 buffer adds 64 KB and would push firmware RAM from 225,244 B to ~289 KB, exceeding the 262,144 B SRAM (7 s exceeds by ~91 KB) | agent |
| 2026-12-22 | Fixed deployment bugs: pitch normalization divides by peak only (not 32768 extra), and `RECORD_STEREO_PAIRS` defaults to 1 to average interleaved stereo I2S pairs into 16 kHz mono | The extra 32768 made frame RMS ~1e-6 below the pitch voicing threshold (all pitch features zero); with 0 stereo pairs the 48,000-sample "3 s" buffer filled in ~1.5 s and time-compressed the audio. Both fixes restored parity and real duration | agent |
