# Audio Classification — Speech / Music / Noise

Signals and Systems Lab project (Fall 2026). A MATLAB pipeline that classifies
3-second audio clips as **speech**, **music** or **noise** using spectral
features (MFCC, ZCR, RMS, energy, spectral centroid, pitch) and a neural
network.

`DECISIONS.md` is the single source of truth for the project; `CHECKLIST.md`
lists the sprint tasks and tests. `docs/PHASE0_SPRINT1.md` documents Phase 0 and
Sprint 1 in full: per-file functionality and status, the dataset preparation
logic, the repository pipeline and the complete changelog.

## MATLAB version

**R2024b** (found on the development machine; confirm the team uses the same
release). Run `ver` in MATLAB to check. Everything must be reproducible on
that release.

## Required toolboxes

| Toolbox | Needed? | Used for |
|---|---|---|
| Signal Processing Toolbox | **Required** | resampling, `butter`/`sosfilt`, `freqz` |
| Statistics and Machine Learning Toolbox | Required by `DECISIONS.md`, not installed on the development machine | `fitcecoc`, `fitcnet`, `kstest2`, `gamrnd`; the code falls back to a kernel least-squares SVM and `patternnet` when it is missing |
| Deep Learning Toolbox | Required only for the fallback MLP | `patternnet`, `train` |
| Audio Toolbox | Optional | cross-check only: `mfcc`, `pitch`, `shiftPitch` |

The core pipeline must run without the Audio Toolbox. On the development
machine the Statistics toolbox is absent, so `train_models` uses the fallbacks
described in the `DECISIONS.md` Change log.

## How to run

Steps 1-3 work now (Sprint 1). Steps 4-7 belong to Sprint 2/3.

1. Download the datasets into `data/raw/` (see `DECISIONS.md` section 3).
2. `startup` — add the code folders to the MATLAB path (once per session).
3. `scripts/s01_build_dataset.m` — build `data/labels.csv` and the 3 s clips.
   Use `s01_build_dataset(true)` for a 20-clip-per-class smoke test.
4. `scripts/s02_extract_features.m` — build `data/features.mat`.
5. `scripts/s03_train.m` — train and save `models/classifier.mat` (Sprint 2).
6. `scripts/s04_evaluate.m` — clean test metrics (Sprint 2).
7. `scripts/s05_noise_robustness.m` — noise experiments (Sprint 3).
8. `demo/classify_audio.m` — classify a single file (Sprint 3).

To regenerate the three Sprint 1 report figures, run
`scripts/make_report_figures.m`; they are written to `results/figures/`.

`startup.m` adds `config.m` plus `src/`, `scripts/`, `tests/` and `demo/` to the
path. It deliberately does **not** add `data/`, because that folder contains
thousands of audio files and would slow MATLAB down. If MATLAB was started in a
different folder, run `run(fullfile('<project>', 'startup.m'))` once. Without
this, `runtests` cannot see `tests/helpers/` or `config.m`.

```matlab
run_sprint(1)            % tests/run_sprint.m
```

## Folder map

```
config.m        every tunable parameter (no magic numbers elsewhere)
data/           raw/ and processed/ (never committed), generated labels.csv/features.mat
src/            reusable functions (features, pitch, noise, models)
scripts/        numbered experiment scripts s01..s05
demo/           single-file classifier and sample clips
models/         saved classifier
tests/          sprint1..3 unit tests, helpers, golden vectors
results/        figures and tables for the report
docs/           theory notes for the viva
report/         report sources
```

## Status

Agent work for Sprint 0 (bootstrap), Sprint 1 (data, preprocessing, features)
and Sprint 2 (pitch, classifier, evaluation) is complete. Sprint 1 produced:

- `data/labels.csv` — 4590 rows (2700 clean clips + 1890 augmented training copies)
- `data/features.mat` — X is 4590 x 63, with `y`, `split`, `source_file`, `filepath`, `aug`, `feature_names`, `config_snapshot`
- `tests/golden/golden_features.mat` — golden feature vector (human review pending)
- `tests/golden/golden_features_sprint1.mat` — the old vector with zero pitch entries
- `results/figures/sprint1_*.png` — waveform/spectrum, filter response, before/after filtering

Sprint 2 adds pitch features (entries 61-63), the phase-vocoder pitch shifter,
the SVM and MLP models, clean test metrics, the pitch comparison and the
ablation table. See `STATUS.md` for the exact artifacts and test counts.

All Sprint 1 unit tests pass (39 tests, 0 failed, 0 incomplete). Remaining
[HUMAN] items: review the golden file, review the figures, write the theory
notes and the report, and prepare the viva.
