# CHECKLIST.md — 3 Sprints, each gated by unit tests

Read `DECISIONS.md` first. Tick boxes as you go. A sprint is **done** only when:
1. every task below is ticked,
2. `runtests('tests/sprintN')` shows **0 failed, 0 incomplete**, and
3. the sprint's **Exit artifacts** exist.

Tests use MATLAB function-based unit tests (`matlab.unittest`), one file per module. Synthetic signals only, so tests never depend on the full datasets, except where marked **[DATA]** (these need the real data downloaded and are run once at the end of the sprint).

Tags: **[AGENT]** local agent does it. **[HUMAN]** a teammate does it (viva and grading depend on understanding).

Create `tests/run_sprint.m` first:
```matlab
function run_sprint(n)
    r = runtests(sprintf('tests/sprint%d', n));
    disp(table(r)); assert(all([r.Passed]), 'Sprint %d has failing tests', n);
end
```

---

## Sprint 0 — Bootstrap (30 min, before Sprint 1)

- [x] [HUMAN] Download datasets from Kaggle into `data/raw/` (UrbanSound8K, GTZAN, one speech dataset). Unzip.
- [x] [AGENT] Create repo skeleton exactly as in `DECISIONS.md` section 6, `.gitignore` (`data/raw/`, `data/processed/`, `*.asv`), empty README with MATLAB version.
- [x] [AGENT] Write `config.m` returning a struct with every parameter from `DECISIONS.md` (fs, clip_len, frame, hop, nfft, n_mels, n_mfcc, band edges, filter order, seed, SNR list, noise models, n_per_class, class order, N_FEATURES = 63, flags `use_filter`, `use_augment`, dataset paths).
- [x] [AGENT] Inspect the real dataset folders, fill "Dataset notes" in `DECISIONS.md`, adjust paths in `config.m`. (Verified 2026-12-11; see Dataset notes.)
- [x] [AGENT] Create `tests/run_sprint.m` and `tests/helpers/make_tone.m` (sine generator) and `make_wav.m` (writes a temp wav for tests).

---

## Sprint 1 — Data, preprocessing, features  (Day 1)

### Tasks
- [x] `src/load_audio.m`: read, mono, resample to fs, fix length (trim from start; pad rules per DECISIONS), remove DC, peak normalize, silence-safe.
- [x] `src/design_filters.m` and `src/apply_bandpass.m`: Butterworth band-pass (SOS, zero-phase forward-backward `sosfilt` with reflection padding). Also export separate low-pass and high-pass designs for the report figures.
- [x] `src/augment.m`: gain, circular time shift, pitch shift (uses `pitch_shift` stub that already works via resample+stretch; refined in Sprint 2 if needed).
- [x] `src/mfcc_custom.m`: framing, Hamming window, FFT, mel filterbank (40), log, DCT-II, drop c0, return `n_frames x 13`.
- [x] `src/frame_features.m`: per-frame ZCR, RMS, log energy, spectral centroid.
- [x] `src/extract_features.m`: assembles the 63-vector in the fixed order. Pitch entries (61-63) return zeros until Sprint 2 (mark `% TODO sprint2`).
- [x] `scripts/s01_build_dataset.m`: builds `data/labels.csv` with splits per DECISIONS (folds for noise; seeded file-level split for music; seeded speaker-level split for LibriSpeech speech; segment before-split rule; short clips concatenated per DECISIONS; per-class cap; augmentation rows train-only).
- [x] `scripts/s02_extract_features.m`: runs the pipeline over `labels.csv` (with `parfor` if available) and saves `data/features.mat`.
- [ ] [HUMAN] Plot and save for the report: waveform and spectrum of one clip per class; filter magnitude/phase response; clip spectrum before vs after filtering.
- [ ] [HUMAN] Start `docs/theory_notes.md`: sampling, frequency response of the filter, spectrum, what ZCR/RMS/energy/centroid show for speech vs music vs noise.

### Unit tests: `tests/sprint1/`

**`test_config.m`**
- all fields from DECISIONS exist; `fs == 16000`; `clip_len*fs == 48000`; `N_FEATURES == 63`; class order equals `{'speech','music','noise'}`.

**`test_load_audio.m`** (uses `make_wav`)
- 44.1 kHz stereo, 1.2 s file -> output is a column vector, length exactly 48000, finite.
- peak abs value <= 1 and mean ~ 0 (|mean| < 1e-3) for a non-silent clip.
- all-zero file -> output all zeros, no NaN/Inf.
- 16 kHz mono 5 s file -> trimmed to 48000 samples, dominant frequency of a 440 Hz tone still 440 +/- 5 Hz after loading.
- missing file -> throws an error with a readable message.

**`test_filters.m`**
- magnitude response (use `freqz` on the SOS) at 20 Hz is at least 30 dB below the 1 kHz response; at 100 Hz and 1 kHz within 1 dB of the passband level.
- a 1 kHz sine passes with RMS ratio in [0.98, 1.02] after `apply_bandpass`; a 20 Hz sine's RMS drops below 5%.
- filter is stable: all SOS poles inside the unit circle; output of an impulse is finite.
- output length equals input length.

**`test_frame_features.m`**
- 440 Hz unit-amplitude sine: mean ZCR = 2*440/16000 +/- 0.005; mean RMS = 0.7071 +/- 0.01; spectral centroid mean within 440 +/- 30 Hz.
- white noise: mean ZCR in [0.45, 0.55]; spectral centroid mean near fs/4 = 4000 +/- 400 Hz.
- all-zero input: ZCR = 0, RMS = 0, no NaN/Inf anywhere.

**`test_mfcc_custom.m`**
- output size is `n_frames x 13` with `n_frames == 1 + floor((48000-400)/160)`.
- output finite and deterministic (two calls identical).
- mel helpers: `mel2hz(hz2mel(f))` equals f within 1e-6 for f in 0..8000.
- filterbank: 40 rows, all entries >= 0, each row peaks at 1 (or sums to a documented normalization), centers increase monotonically.
- 300 Hz tone vs 3000 Hz tone give clearly different mean MFCC vectors (Euclidean distance > 1).
- Informational only (log, do not fail): correlation with MATLAB `mfcc` if Audio Toolbox exists.

**`test_extract_features.m`**
- returns a 1 x 63 finite row vector for: tone, white noise, silence.
- deterministic: same input twice gives identical output.
- amplitude invariance: `x` and `0.3*x` (before normalization inside the pipeline) give the same features within 1e-6.
- band-pass flag: with `use_filter = false` vs `true` a clip containing a 20 Hz component gives different features; with the flag true, adding a 20 Hz hum changes the features by < 5% relative norm.
- **golden vector:** on first approved run the agent saves `tests/golden/golden_features.mat` (feature vector for a fixed synthetic clip); later runs compare with tolerance 1e-9. [HUMAN] reviews and commits the golden file.

**`test_augment.m`**
- gain: output RMS ratio matches the requested dB within 0.1 dB (apply on a clip before the final normalization step, test the function directly).
- time shift: length preserved; sorted sample magnitudes identical (it is circular).
- pitch shift: length preserved (48000); a 440 Hz tone shifted +12 semitones peaks at 880 Hz +/- 5%; shifted -12 gives 220 Hz +/- 5%.
- fixed seed gives the same augmentation twice.

**`test_labels_split.m`** **[DATA]**
- `labels.csv` has only the three class names; no duplicate `filepath`.
- no `source_file` appears in more than one split.
- no LibriSpeech **speaker id** (parsed from `dev-clean/<speaker>/<chapter>/...`) appears in more than one split.
- noise rows: train from folds 1-7, val from 8-9, test from 10 (parse from path).
- `aug == 1` rows exist only in train; val/test contain none.
- per-class counts <= `n_per_class` and class balance within 10% across classes in each split.
- every listed file exists on disk.

### Exit artifacts
`data/labels.csv`, `data/features.mat`, the three spectrum/filter figures, golden file, README stub. Log counts in DECISIONS "Dataset notes". The Sprint 1 report must state the final clip counts per class and split and how many noise clips needed concatenation.

---

## Sprint 2 — Pitch, classifier, evaluation  (Day 2)

### Tasks
- [x] `src/pitch_autocorr.m` (primary) and `src/pitch_cepstrum.m` (comparison) per DECISIONS: frame 40 ms, hop 10 ms, search 60-500 Hz, voicing rule. Return `f0` per frame (0 when unvoiced) and voiced flags.
- [x] `src/pitch_shift.m`: finalize the pitch shifter. (Phase vocoder; see the Change log.)
- [x] Update `extract_features.m` entries 61-63 with the autocorrelation pitch stats; re-run `s01_build_dataset.m` and `s02_extract_features.m` (augmented clips use the new shifter).
- [x] `src/train_models.m`: SVM baseline and MLP; train-only standardization; select by validation accuracy; save `models/classifier.mat` (also save the other model for the report). (Documented fallbacks used because the Statistics toolbox is missing; see the Change log.)
- [x] `src/predict_clip.m`, `src/metrics.m` (accuracy, confusion matrix, per-class P/R/F1). (`predict_features.m` is the shared batch path.)
- [x] `scripts/s03_train.m`, `scripts/s04_evaluate.m`: writes `results/tables/clean_metrics.csv`, `results/figures/confusion_svm.png`, `confusion_mlp.png`.
- [x] Pitch comparison experiment: autocorrelation vs cepstrum vs MATLAB `pitch` (if present) on synthetic tones at SNR 20/10/0 dB and on a few speech clips; save table and figure to `results/`. (Audio Toolbox absent, so MATLAB `pitch` is skipped.)
- [x] Ablation: accuracy with and without pitch features, and with and without MFCC, on validation. Save table.
- [ ] [HUMAN] Write theory notes: autocorrelation and cepstrum pitch, MFCC derivation steps and why mel scale, why standardize, what the confusion matrix says. Explain one wrong prediction.

### Unit tests: `tests/sprint2/`

**`test_pitch.m`**
- pure sines at 100, 220, 440 Hz (3 s): median f0 within 2% for both autocorrelation and cepstrum methods; voiced ratio > 0.9.
- harmonic complex tone (f0 = 150 Hz, harmonics 1-5, equal amplitude): median f0 = 150 +/- 3 Hz (no octave error: not 75 or 300).
- white noise: voiced ratio < 0.2.
- silence: all frames unvoiced, `f0 == 0`, no NaN/Inf.
- 200 Hz tone + noise at 10 dB SNR: median f0 within 5% of 200.
- sine outside range (600 Hz): does not return an in-range spurious value as voiced with high confidence (voiced ratio < 0.3 or f0 documented as clipped).

**`test_pitch_shift.m`**
- length preserved; +7 semitones multiplies the dominant frequency of a 300 Hz tone by 2^(7/12) within 3%; shifting +n then -n returns a signal whose spectral peak is within 3% of the original.

**`test_features_with_pitch.m`**
- 440 Hz tone: feature 61 (f0 mean) is 440 +/- 2%; feature 63 (voiced ratio) > 0.9.
- noise: feature 63 < 0.2.
- vector length still 63, finite, golden vector from Sprint 1 only differs in entries 61-63 (update golden after human review).

**`test_split_no_leakage.m`** **[DATA]**
- `source_file` sets of train, val, test are pairwise disjoint (loaded from `features.mat`).
- no `aug == 1` row in val/test.
- no NaN/Inf in `X`; `size(X,2) == 63`; every class has at least 50 test rows.

**`test_train_models.m`** (synthetic 3-class data, runs in < 60 s)
- build 3 classes from tones, harmonic complexes and white noise; extract features; train; test accuracy >= 0.90.
- saved struct has fields `mdl, mu, sigma, classes, version`, and `mu` equals `mean(Xtrain)` exactly (proves train-only standardization).
- `classes` order equals `{'speech','music','noise'}`.
- retraining with the same seed gives identical predictions.

**`test_predict_and_metrics.m`**
- `predict_clip` returns a label from the class set and confidence in [0, 1].
- save/load `classifier.mat` round trip gives identical predictions.
- `metrics` on a hand-built 3x3 confusion matrix reproduces hand-computed accuracy, precision, recall, F1 (to 1e-12).

**`test_clean_accuracy.m`** **[DATA]**
- clean test accuracy of the saved model >= 0.75 (hard gate). Prints, but does not fail on, whether >= 0.85.

### Exit artifacts
`models/classifier.mat`, `results/tables/clean_metrics.csv`, confusion matrices, pitch comparison and ablation tables, filled theory notes.

---

## Sprint 3 — Noise robustness, demo, packaging  (Day 3)

### Tasks
- [x] `src/noise_models.m` and `src/add_noise.m`: Gaussian, Rayleigh, Nakagami-m, scaled to the exact target SNR (DECISIONS section 5). Optional block-fading variant if time permits.
- [x] `scripts/s05_noise_robustness.m`: test split, SNR in {20, 10, 5, 0, -5} dB, models {gaussian, rayleigh, nakagami m=0.5,1,2}, filter on/off. Writes `results/tables/noise_robustness.csv` and `results/figures/accuracy_vs_snr.png`.
- [x] `demo/classify_audio.m`: file path in, label and confidence out; handles any sample rate or channel count; prints a one-line result. Add 8-10 clips to `demo/samples/` (10 test-split clips, 2 noisy; no self-recorded clip).
- [x] `scripts/run_all.m`: runs s01..s05 with a `--tiny` style flag (`cfg.tiny = true` uses ~20 clips per class) for a quick smoke test.
- [x] Write README: requirements, MATLAB version, how to run, expected outputs, folder map, results summary.
- [x] Extra: `scripts/exp_bandlimit.m` gives the 4 kHz low-pass experiment (clean 0.9778, 4 kHz 0.9210).
- [x] Extra: `tests/sprint3/test_package.m` checks README, file sizes, model fields and that `run_all` tiny mode changes no real file.
- [ ] [HUMAN] Report (20 marks): introduction, literature (spectrum, filtering, pitch, MFCC, Rayleigh/Nakagami), method with the pipeline diagram, results (clean, noise robustness, pitch comparison, ablation), limitations (dataset mismatch, class definition of noise, small data), conclusion, references, contribution table. Print hard copy.
- [ ] [HUMAN] Viva prep: each member explains the full pipeline to the others for 10 minutes, then answers 5 questions about code they did not write.
- [ ] [HUMAN] Package: zip containing code, `models/`, report PDF, README, demo samples. No raw datasets. Test: unzip on another machine, run `demo/classify_audio.m` and `run_all` in tiny mode. Upload to LMS at least a day before the deadline.

### Unit tests: `tests/sprint3/`

**`test_noise_models.m`**
- for each model (`gaussian`, `rayleigh`, `nakagami` with m = 0.5, 1, 2) and each SNR in the list: measured SNR of `add_noise(x, snr, ...)` equals target within 0.1 dB (x = 440 Hz tone and x = speech-like synthetic clip).
- raw generators with 1e5 samples: mean of `r.^2` is 1 +/- 0.05 for Rayleigh (Omega = 1) and each Nakagami m.
- Nakagami m = 1 vs Rayleigh: two-sample KS test (`kstest2`) on the envelope, p > 0.01.
- m = 0.5 envelope has larger variance of `r.^2` than m = 2 (variance of `r.^2` equals 1/m for Omega = 1, within 10%).
- noise signs are symmetric: |mean(n)| < 0.02 for Rayleigh/Nakagami additive noise.
- same seed gives identical noise; different calls give different noise; output length equals input; no NaN/Inf; silent input returns silence without error or divide-by-zero.

**`test_robustness_pipeline.m`** (tiny synthetic test set, < 60 s)
- `s05` logic function returns a table with exactly `n_models * n_snr * 2` rows (filter on/off), columns as specified, accuracy in [0, 1].
- noise-free accuracy computed by the robustness code equals the Sprint 2 clean accuracy for the same data (consistency check).
- at 20 dB Gaussian noise accuracy is within 0.15 of the clean accuracy on the synthetic set; at -5 dB accuracy is not higher than at 20 dB for the Gaussian model (monotone sanity at the extremes).

**`test_classify_audio.m`**
- for each wav in `demo/samples/`: returns label in the class set, confidence in [0, 1], runs in < 5 s.
- a stereo 44.1 kHz copy of a sample gives the same label as its 16 kHz mono version for at least 8 of 10 samples.
- missing file or empty file -> clear error message, not a MATLAB stack trace from deep inside.

**`test_demo_matches_pipeline.m`** (the train/inference parity test)
- for 20 test-split clips: `classify_audio` label equals the label from `predict_clip` on `extract_features` output from the batch pipeline, for 20 of 20 clips. Any mismatch means the demo reimplemented something; fix by calling the shared functions.

**`test_package.m`**
- `README.md` exists and mentions MATLAB version, how to run, and the toolbox list.
- repo has no files larger than 50 MB outside `data/raw/` (and `data/raw/` is gitignored).
- `models/classifier.mat` loads and contains `mdl, mu, sigma, classes, version`.
- `run_all` in tiny mode finishes without error.

### Exit artifacts
`results/tables/noise_robustness.csv`, `accuracy_vs_snr.png`, demo samples, README, report PDF, zipped submission, rehearsed viva.

---

## Final gate (all must be true before upload)

- [ ] `run_sprint(1)`, `run_sprint(2)`, `run_sprint(3)` all pass.
- [ ] Clean test accuracy and noise robustness numbers in the report match `results/tables/`.
- [ ] Report states the dataset mismatch (UrbanSound8K has no speech/music) and what was used instead.
- [ ] Report states which noise-model interpretation was used.
- [ ] Every member can open each file in `src/` and explain it.
- [ ] Hard copy printed, soft copy and source zipped, uploaded to LMS before 15 Dec 2026.
