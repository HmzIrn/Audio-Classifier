# STATUS — Sprint 2 complete

Last update: 2026-12-11. This is the hand-over note. `DECISIONS.md` is the
source of truth.

## Sprint 2 result

- `run_sprint(1)`: **39 passed, 0 failed, 0 incomplete**
- `run_sprint(2)`: **23 passed, 0 failed, 0 incomplete**
- Clean test accuracy: SVM 0.9630, MLP 0.9778. Validation chose the **SVM**
  (0.9728 vs 0.9679), so `models/classifier.mat` is the SVM.
- All exit artifacts exist (see list below).

## Environment facts

- MATLAB R2024b. Signal Processing and Deep Learning toolboxes are present.
- **Statistics and Machine Learning Toolbox is NOT installed** (`toolbox/stats`
  is absent; `fitcecoc`, `fitcnet`, `pdist2`, `kstest2`, `gamrnd` are
  undefined), although a license exists. `train_models` uses documented
  fallbacks: a kernel least-squares SVM and `patternnet`. If the toolbox is
  installed, the same code switches to `fitcecoc` / `fitcnet` automatically.
- Audio Toolbox is NOT installed. The MATLAB `pitch` cross-check is skipped.

## What was done

1. Verified Sprint 1 (39 tests) and the previous agent's pitch files.
   The cepstrum estimator failed; fixed it by keeping only cepstral candidates
   that are also autocorrelation periods, plus an "above 500 Hz pure tone"
   guard. `test_pitch` now passes, including 150 Hz no-octave and 600 Hz
   rejection. Created `test_pitch_shift` (phase vocoder, +7 semitones and
   round trip pass).
2. Features: entries 61-63 hold f0 mean, f0 std and voiced ratio. Regenerated
   all 4590 clips (`s01_build_dataset`, new phase-vocoder augmented copies) and
   `data/features.mat` (4590 x 63, 267.7 s). Golden vector updated; entries
   1-60 unchanged to better than 1e-9. Old vector kept as
   `tests/golden/golden_features_sprint1.mat`. **Golden needs human review.**
3. Models: `train_models`, `predict_features`, `predict_clip`, `metrics` with
   train-only standardization stored in the model struct.
4. `scripts/s03_train.m` writes `models/classifier.mat`, `model_svm.mat`,
   `model_mlp.mat`, `model_selection.csv`. `scripts/s04_evaluate.m` writes
   `clean_metrics.csv`, `confusion_svm.csv/.png`, `confusion_mlp.csv/.png`.
5. Pitch comparison: `results/tables/pitch_comparison.csv`,
   `results/figures/pitch_comparison.png`, plus
   `results/figures/pitch_shift_spectrum.png`.
6. Ablation (validation, SVM): all 0.9728, no pitch 0.9358, no MFCC 0.9259,
   no MFCC and no pitch 0.8914. `results/tables/ablation.csv`.
7. Data tests `test_split_no_leakage` and `test_clean_accuracy` pass.
8. Top misclassified clips: `results/tables/misclassified.csv`.

## Deviations logged in DECISIONS.md

- Phase-vocoder pitch shifter (Sprint 1 OLA stub removed).
- Cepstrum candidate verification + above-range tone guard.
- Statistics toolbox missing: kernel LS-SVM and patternnet fallbacks.
- patternnet fallback uses default `tansig` (poslin stalled at 0.68) and 1000
  epochs.
- Sprint 1 zero-pitch test replaced; golden regenerated (human review pending).

## Warning for the report

Speech is classified perfectly on test (135/135). The three classes come from
three datasets with different recording conditions, so part of the accuracy may
come from dataset artifacts (bandwidth, loudness, noise floor) rather than the
sound type. The ablation supports this: 8 non-MFCC, non-pitch frame statistics
still give 0.891 validation accuracy. The report must say this.

## Remaining work

- Sprint 3 only (noise robustness, demo, packaging).
- HUMAN: review the golden vector and figures, write theory notes and report,
  prepare viva, install the Statistics toolbox if the team wants the exact
  `fitcecoc`/`fitcnet` path.
