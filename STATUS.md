# STATUS — Sprint 3 complete

Last update: 2026-12-11. This is the hand-over note. `DECISIONS.md` is the
source of truth.

## Sprint 2 result

- `run_sprint(1)`: **39 passed, 0 failed, 0 incomplete**
- `run_sprint(2)`: **23 passed, 0 failed, 0 incomplete**
- Clean test accuracy: SVM 0.9630, MLP 0.9778. Validation: SVM 0.9728, MLP
  0.9679. `models/classifier.mat` is now the **MLP** because the assignment
  brief requires a neural network; the SVM is the baseline in
  `models/model_svm.mat` (see the DECISIONS.md Change log).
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

## Sprint 3 progress

- Step 0: `models/classifier.mat` is the MLP (brief requirement); the SVM
  stays as the baseline. No Sprint 3 code or test uses Statistics toolbox
  functions (no `gamrnd`, `kstest2`, `pdist2`, `datasample`, `randsample`,
  `normpdf`).
- Item 1 (noise models): `src/noise_models.m` and `src/add_noise.m` done.
  `test_noise_models.m`: 9 passed. All generators are unit variance; measured
  SNR matches the target. Nakagami m = 0.5 uses `randn.^2` (Gamma(1/2, 2)),
  not `0.5*randn.^2`; the 0.5 factor would break Omega = 1 (see DECISIONS).
- Item 2 (robustness): `scripts/s05_noise_robustness.m` and the logic
  function `scripts/evaluate_noise_robustness.m` done. Table has 50 rows.
  `test_robustness_pipeline.m`: 3 passed.
- Item 3 (4 kHz experiment): `scripts/exp_bandlimit.m` done. Clean 0.9778,
  band-limited 0.9210 (-5.7 points).
- Item 4 (demo): `demo/classify_audio.m` and 10 test-split samples in
  `demo/samples/` done.
- Item 5 (run_all): done; tiny outputs go to `tiny/` (gitignored) through the
  `AUDIO_TINY_ROOT` override in `config.m`.

## Key Sprint 3 finding

Noise robustness is poor. Only the 20 dB, filter-on conditions stay above the
hard gate 0.75 (0.87-0.88). At 10 dB accuracy is about 0.56, and at 0 dB and
below about 0.33: the model predicts nearly every clip as noise. The band-pass
helps at 20 dB (0.70 filter off vs 0.87 filter on). The report must state this
limitation; training on noisy copies would be the next improvement.

## Remaining work

- All agent items are done. `run_sprint(3)`: **23 passed, 0 failed,
  0 incomplete** (exit 0).

## Final test counts

- `run_sprint(1)`: 39 passed, 0 failed.
- `run_sprint(2)`: 23 passed, 0 failed.
- `run_sprint(3)`: 23 passed, 0 failed (classify_audio 5, demo parity 1,
  noise models 9, package 5, robustness 3).

## Optional extension (new files only)

- Clean test accuracy of the saved MLP with the band-pass OFF (same model, no
  retraining, no noise): **0.9160**. With the filter ON it is 0.9778. The row
  is `snr_db = Inf`, `use_filter = 0` in
  `results/tables/noise_robustness_with_clean.csv` (51 rows; the 50 Sprint 3
  rows are copied unchanged).
- Noise-augmented MLP: one noisy copy per TRAIN row (clean and augmented
  copies, never validation or test), random model, random m, SNR uniform in
  [-5, 20] dB, seeded. Saved as `models/model_mlp_noiseaug.mat`; the clean
  model is untouched. Clean test accuracy **0.9654** (validation 0.9654).
- Robustness, band-pass ON (`results/tables/noise_robustness_noiseaug.csv`,
  25 rows): 20 dB 0.9595, 10 dB 0.9610, 5 dB 0.9477, 0 dB 0.9220, -5 dB
  0.8469 (mean over the 5 noise models). The clean model at -5 dB is 0.3333.
  Figure: `results/figures/accuracy_vs_snr_noiseaug.png`.
- No existing result file or the clean model was changed. The contract still
  says noise is added only in the robustness tests; this is a labelled extra
  (see the DECISIONS.md Change log).

## Repo cleanup

- 2026-12-11: cleanup done. Removed the leftover `tiny/` smoke-test output
  (gitignored; `run_all` rebuilds it). No other file deleted. Tests after
  cleanup: `run_sprint(1)` 39, `run_sprint(2)` 23, `run_sprint(3)` 23
  passed, 0 failed. Commit `e5b9cc5`.

## AZ3166 deployment update (2026-12-22)

- Diagnosed the hardware speech/music failure: the old model relied on
  recording conditions and leading ~1 s room tone/low-frequency microphone
  colouration; on `demo/mic_capture.wav` it predicted `music 0.999`. Earlier
  pitch-scaling and stereo-capture bugs were already fixed.
- Added active-frame gating (`cfg.active_gate_db = 20`,
  `cfg.active_min_frames = 5`) to both `deploy_features.m` and
  `az_features.c` (two-pass extractor; exact MATLAB/C agreement), plus
  domain augmentation `deploy_domain_augment.m` (2 synthetic mic/room/channel
  copies per train row), `cfg.mlp_l2_lambda = 1e-4` and clean-validation early
  stopping (`cfg.mlp_max_fail = 20`).
- Retrained/exported `models/model_az3166_deploy.mat`: clean validation 0.9506,
  test 0.9383; noisy test 0.9358/0.9383/0.9432/0.9210/0.8519 at 20/10/5/0/-5
  dB; synthetic low-pass 2500/1500/800/500 Hz = 0.9185/0.9235/0.9309/0.9012,
  band-pass 300-3400 Hz = 0.7975, 1 s leading silence = 0.9481. Real mic
  capture predicts **speech 0.977** (robust to skipping 0.8-1.0 s or 200 Hz
  high-pass).
- Duration sweep with the production model: 1.5/2.0/2.5/3.0 s =
  0.9383/0.9481/0.9481/0.9383. Kept 3 s; a 5 s int16 buffer would need ~289 KB
  RAM > 256 KB SRAM.
- Host parity harness passes **5/5** (`max |dP|` 3.6e-6). PlatformIO firmware
  builds successfully: RAM 225,244 B (85.9%), flash 265,200 B (25.3%).
  Physical board flashing/bench test still not done here.
- What separates speech/music on these features: speech alternates voiced
  vowels and quiet/unvoiced consonants (rapid energy/MFCC/formant modulation,
  pauses, pitch present only on a subset of frames) while music is sustained
  harmonic structure (steadier energy/spectrum, stable pitch, high voiced
  ratio, rhythmic/low-frequency regularity); noise lacks stable formants or
  harmonic pitch.

## Remaining (human)

- Review the golden vector and figures, write theory notes and the report,
  prepare the viva, install the Statistics toolbox if the team wants the exact
  `fitcecoc`/`fitcnet` path, record one self-made demo clip, and zip the
  submission.
