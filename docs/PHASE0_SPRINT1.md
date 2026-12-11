# Phase 0 + Sprint 1 — Complete Documentation and Changelog

**Project:** Audio Classification — Speech / Music / Noise
**Course:** Signals and Systems Lab, Fall 2026
**Document date:** 2026-12-11
**MATLAB version:** R2024b
**Scope:** Phase 0 (Sprint 0, bootstrap) and Sprint 1 (data, preprocessing, features).
Sprint 2 and Sprint 3 are explicitly out of scope and were not started.

**Sources of truth, in order:**

1. `DECISIONS.md` — every project decision and the authoritative change log.
2. `CHECKLIST.md` — sprint tasks, exit artifacts and test specifications.
3. The code and generated artifacts described below.

If this document and `DECISIONS.md` ever disagree, `DECISIONS.md` wins.

---

## 1. Status at a glance

| Item | Result |
|---|---|
| Sprint 1 test suite | **39 passed, 0 failed, 0 incomplete** |
| Test command | `run_sprint(1)` |
| Code Analyzer | **41 `.m` files checked, 0 messages** |
| Clean clips per class | **900** (630 train / 135 val / 135 test) |
| `data/labels.csv` | **4590 rows** (2700 clean + 1890 augmented train copies) |
| `data/features.mat` | **4590 x 63**, all finite |
| Processed clips on disk | **4590 WAV files, 420.4 MB** |
| `s02_extract_features.m` runtime | **116 s** |
| Report figures | **3 PNG files** generated |
| Golden vector | `tests/golden/golden_features.mat` exists; human review pending |
| Sprint 2 / Sprint 3 | **Not started** |

Sprint 1 was accepted only after `run_sprint(1)` reported zero failures and zero
incomplete tests. No test was weakened to reach that state; the test-driven
corrections are listed in section 7.2.

---

## 2. Phase 0 (Sprint 0) — bootstrap

### 2.1 Goal

Create a repository that any teammate can open, understand and run, and verify
the real dataset folders before writing any pipeline code.

### 2.2 Tasks completed

| Task | Owner | Status | Evidence |
|---|---|---|---|
| Download UrbanSound8K, GTZAN and one speech dataset into `data/raw/` and unzip | HUMAN | Done | Real folders present; dataset notes verified |
| Create the repository skeleton from `DECISIONS.md` section 6 | Agent | Done | All folders and placeholder files exist |
| Add `.gitignore` for `data/raw/`, `data/processed/`, `*.asv` | Agent | Done | `.gitignore` |
| Write an initial README with MATLAB version and toolbox table | Agent | Done | `README.md` |
| Write `config.m` with every tunable parameter | Agent | Done | `config.m`, checked by `test_config.m` |
| Inspect the real dataset folders and fill the Dataset notes | Agent | Done | `DECISIONS.md` section 3 |
| Adjust `config.m` paths to the real folder names | Agent | Done | `config.m`, path change log rows |
| Create `tests/run_sprint.m` | Agent | Done | `tests/run_sprint.m` |
| Create test helpers `make_tone.m` and `make_wav.m` | Agent | Done | `tests/helpers/` |
| Add `startup.m` so every teammate loads the same path | Agent | Done | `startup.m` |

The agent did **not** download any dataset. The Kaggle download was the HUMAN
task; the agent only inspected what was already present.

### 2.3 Repository skeleton

```
audio-classification/
├── README.md                  project overview and run instructions
├── DECISIONS.md               source of truth + Change log
├── CHECKLIST.md               sprint tasks, tests and exit artifacts
├── config.m                   every tunable number
├── startup.m                  path setup for a MATLAB session
├── .gitignore                 raw/processed data and MATLAB autosaves
├── data/
│   ├── raw/                   datasets (gitignored, never modified)
│   ├── processed/             generated 3 s clips (gitignored)
│   ├── labels.csv             generated clip index
│   └── features.mat           generated feature matrix
├── src/                       reusable functions
├── scripts/                   s01..s05 + report figures + run_all
├── demo/                      single-file classifier (Sprint 3)
├── models/                    saved classifier (Sprint 2)
├── tests/
│   ├── run_sprint.m
│   ├── helpers/               synthetic signals and temp WAVs
│   ├── sprint1/               8 test files (39 tests)
│   ├── sprint2/               empty until Sprint 2
│   ├── sprint3/               empty until Sprint 3
│   └── golden/                golden feature vector
├── results/
│   ├── figures/               Sprint 1 report figures
│   └── tables/                Sprint 2/3 metrics tables
├── docs/                      theory notes and this document
└── report/                    report sources
```

Some folders contain a `.gitkeep` so the empty structure survives version
control. A `.git` repository was **not** initialized in this workspace; the
folder is a plain project directory.

### 2.4 Environment and toolboxes

| Item | Value |
|---|---|
| MATLAB | R2024b |
| Signal Processing Toolbox | Required and used: `resample`, `butter`, `tf2sos`, `sosfilt`, `freqz`, `hamming` |
| Statistics and Machine Learning Toolbox | Required for Sprint 2/3 (`fitcecoc`, `fitcnet`, `kstest2`, `gamrnd`) |
| Audio Toolbox | Not available on the development machine; only used as an optional cross-check |
| External services / Python | None. MATLAB only |

The core pipeline does not depend on the Audio Toolbox. The MFCC cross-check
prints a skip message when the toolbox is absent.

### 2.5 Dataset inspection results

These are the verified real counts, not assumptions. They are also recorded in
`DECISIONS.md` under “Dataset notes”.

| Dataset | Files | Format | Sample rate | Duration | Notes |
|---|---:|---|---|---|---|
| UrbanSound8K | 8732 | WAV | 8 kHz to 192 kHz, mono and stereo | 0.050 s to 4.037 s; median 4.000 s | 10 folds; CSV has 8732 rows; two classes excluded |
| GTZAN | 1000 | WAV | 22050 Hz | 29.932 s to 30.649 s; median 30.013 s | 10 genres; one unreadable file |
| LibriSpeech dev-clean | 2703 | FLAC | 16 kHz mono | Sample of 200: min 1.535 s, median 6.325 s, max 26.900 s | 40 speakers, 97 chapters |

**Known bad file:** `GTZAN/genres_original/jazz/jazz.00054.wav` cannot be read
(`audioread` reports “The file type is not supported”). The dataset builder
skips it with a warning and still reaches the target clip counts.

**UrbanSound8K usable pool:** after excluding `street_music` and
`children_playing`, **6732 source clips** remain.

Usable sources per fold after the exclusions:

| Fold | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Clips | 673 | 688 | 725 | 790 | 736 | 623 | 638 | 606 | 616 | 637 |

### 2.6 Path corrections made in Phase 0

| Dataset | Initial assumption | Actual path |
|---|---|---|
| UrbanSound8K | `data/raw/urbansound8k/audio/...` and `.../metadata/UrbanSound8K.csv` | `data/raw/Urban8KSounds/fold1..fold10/*.wav` and `data/raw/Urban8KSounds/UrbanSound8K.csv` |
| GTZAN | `data/raw/gtzan` | `data/raw/GTZAN` |
| Speech | `data/raw/speech` | `data/raw/LibriSpeech/dev-clean/<speaker>/<chapter>/*.flac` |

The speech dataset was chosen as **LibriSpeech dev-clean** because it is the
speech corpus that was actually downloaded.

### 2.7 Repository-preparation decisions

1. **One configuration file.** Every tunable number lives in `config.m`; code
   files contain no magic numbers. `test_config.m` checks the critical values.
2. **Tests are part of the repository.** Each module has a function-based
   `matlab.unittest` file. `run_sprint(n)` runs the whole sprint folder and
   asserts that every test passed.
3. **Synthetic test signals only.** Unit tests do not depend on the large
   datasets, except `test_labels_split.m`, which is explicitly a `[DATA]` test.
4. **Raw data is never committed or modified.** `.gitignore` excludes
   `data/raw/` and `data/processed/`. Generated `labels.csv` and `features.mat`
   are small enough to keep (8.5 MB, below the 50 MB rule).
5. **Reproducibility.** Every script starts with `rng(cfg.seed)` and seed 42.
6. **Code readability.** Comments use course concepts: sampling, spectrum,
   frequency response, LTI filtering. The goal is that every teammate can
   explain every file in the viva.

---

## 3. Sprint 1 — preprocessing and feature pipeline

### 3.1 End-to-end data flow

```
raw source file
    |
    |  read -> average channels -> resample to 16 kHz
    v
split assignment (BEFORE any segmentation)
    |
    |  duration >= 3 s?  yes -> take a random 3 s segment
    |                    no  -> concatenate short sources from the same split
    v
remove DC -> peak normalize -> write 3 s WAV
    |
    |  training split only: one augmented copy
    v
data/labels.csv
    |
    |  s02: read processed WAV -> src/extract_features.m
    v
normalize -> optional band-pass -> framing -> MFCC + deltas + frame statistics
    |
    v
63-value feature vector -> data/features.mat
```

### 3.2 Loading and normalization (`src/load_audio.m`)

`load_audio(path, cfg)` performs the standard single-file pipeline:

1. Check that the file exists; give a readable error if not.
2. Read with `audioread`; give a readable error if decoding fails.
3. Average channels so the signal is mono.
4. Resample to `cfg.fs = 16000 Hz` when the file has another sample rate.
   This is the sampling-theorem step: the spectrum is mapped onto the new
   frequency axis without changing the sound.
5. Fix the length to exactly `cfg.clip_samples = 48000` samples (3 s):
   - longer files keep their first 3 s;
   - shorter files are zero-padded.
6. Subtract the mean (remove DC) and divide by the peak absolute value.
   A silent clip stays all zeros; it never becomes `NaN` or `Inf`.

The dataset builder has its own private `read_source` helper because it must
read a source **without fixing the length**: it needs the full clip to cut an
arbitrary 3 s segment and to join short clips. Durations are measured first
with `audioinfo`. `load_audio` always fixes the length, which would destroy
that information. `load_audio` is used for single-file inference, tests and the
report figures.

### 3.3 Band-pass filtering (`src/design_filters.m`, `src/apply_bandpass.m`)

The filter keeps the band **80 Hz to 7000 Hz**:

- `design_filters` calls `butter(4, [80 7000]/8000, 'bandpass')`.
  The order parameter is 4, which produces an **8th-order band-pass**
  (4 poles per edge), stored as 4 second-order sections (SOS).
  SOS is used because high-order polynomial coefficients are numerically
  sensitive.
- The same function also exports separate low-pass and high-pass designs for
  the report figures.
- `apply_bandpass` applies the filter **zero-phase**:
  1. reflect one second of samples at each end;
  2. run `sosfilt` forward;
  3. reverse the signal, run `sosfilt` again, reverse back;
  4. remove the padding.

The forward and backward passes cancel the phase response, so the output has
the same length as the input and no phase delay. The passband magnitude stays
near 1. This is still LTI filtering: the magnitude response decides which
frequencies are kept.

**Why not `filtfilt`?** `filtfilt` does not take an SOS matrix. The observed
RMS gain of about **426** came from calling `filtfilt(f.sos, f.g, x)`: the SOS
matrix became the numerator `b` and the scalar gain became the denominator `a`,
which is not a valid filter description. A correct transfer-function call
(`filtfilt(sos2tf(f.sos, f.g))`) gives unit passband gain, so `filtfilt` itself
is not unstable here. We keep the padded forward-backward `sosfilt` because it
uses the numerically stable SOS form directly and still cancels phase. The
corrected diagnosis is recorded in the `DECISIONS.md` Change log.

### 3.4 Framing (`src/frame_signal.m`)

The signal is cut into overlapping frames:

- frame length: 25 ms = **400 samples**;
- hop: 10 ms = **160 samples**;
- number of frames for a 3 s clip:

```
n_frames = 1 + floor((48000 - 400) / 160) = 298
```

There is no zero-padding at the end. If the signal is shorter than one frame,
the function raises a clear error.

### 3.5 MFCC from scratch (`src/mfcc_custom.m` and mel helpers)

`mfcc_custom` does not call MATLAB's `mfcc`. It implements every step:

1. Frame the signal with `frame_signal` (400/160).
2. Apply a periodic Hamming window to reduce spectral leakage.
3. Take a 512-point FFT of each frame.
4. Keep the one-sided power spectrum (257 bins, 0 to 8000 Hz).
5. Pass the power spectrum through **40 triangular mel filters**.
6. Take the natural log of each mel energy, adding `eps` to avoid `log(0)`.
7. Apply DCT-II along the mel axis.
8. Drop `c0` and keep `c1..c13`.

The mel scale is:

```
mel = 2595 * log10(1 + f / 700)
f   = 700 * (10^(mel / 2595) - 1)
```

The 40 triangles are spaced evenly in mel between 0 Hz and 8 kHz, so low
frequencies get finer resolution than high frequencies. Each triangle peaks at
1. The DCT decorrelates the overlapping mel energies; the first few
coefficients describe the overall spectral shape. `c0` is dropped because it
only carries total energy, which is already represented by the RMS and energy
features.

### 3.6 Frame-level time and spectrum features (`src/frame_features.m`)

For each frame:

| Feature | Definition | What it shows |
|---|---|---|
| ZCR | sign changes between non-zero samples, divided by frame length | High for noise/hiss, lower for voiced speech and tonal music |
| RMS | `sqrt(mean(x.^2))` | Loudness / signal strength |
| Log energy | `log10(sum(x.^2) + eps)` | Frame energy on a compressed scale |
| Spectral centroid | power-weighted average frequency | Low for bass/hum, high for hiss and bright sounds |

Two implementation details matter:

- Values within `cfg.zcr_threshold = 1e-11` of zero are treated as zero, and
  sign changes are counted between the remaining non-zero samples. This keeps
  ZCR gain-invariant and avoids numerical sign flips at exact zeros.
- The centroid uses the **power spectrum** (`|X|^2`), not the magnitude.
  Magnitude weighting let low-level spectral leakage pull a 440 Hz tone to
  about 581 Hz; power weighting keeps it near 440 Hz.

### 3.7 Delta-MFCC (`delta_mfcc`, inside `extract_features.m`)

The delta features are the local regression slope of each MFCC over
`+/- cfg.delta_window = 2` frames:

```
D(t) = sum_{n=1..2} n * (C(t+n) - C(t-n)) / (2 * sum_{n=1..2} n^2)
```

Frames at the edges repeat the first/last frame so every frame gets a value.
Deltas describe how the cepstrum changes over time, which helps distinguish
steady music from changing speech and noise.

### 3.8 The fixed 63-value feature vector (`src/extract_features.m`)

This is the **only** place where the feature vector is assembled. Training,
evaluation, noise tests and the demo must all call this function.

| Index | Content |
|---|---|
| 1–13 | MFCC mean, `c1..c13` |
| 14–26 | MFCC standard deviation |
| 27–39 | delta-MFCC mean |
| 40–52 | delta-MFCC standard deviation |
| 53–54 | ZCR mean, ZCR standard deviation |
| 55–56 | RMS mean, RMS standard deviation |
| 57–58 | log frame energy mean, standard deviation |
| 59–60 | spectral centroid mean, standard deviation (Hz) |
| 61–63 | pitch f0 mean, f0 standard deviation, voiced ratio — **zeros until Sprint 2** |

`extract_features` normalizes the input again (remove DC, peak to 1) so the
features do not depend on input gain. It applies the band-pass only when
`cfg.use_filter` is true.

### 3.9 Augmentation (`src/augment.m`, `src/pitch_shift.m`)

One augmented copy is made for each **training** clip. Validation and test
clips are never augmented. The three operations are:

1. **Gain:** random change in `+/-6 dB`.
2. **Circular time shift:** random shift in `+/-0.5 s`. Circular means samples
   leaving one end come back at the other end, so the length is preserved.
3. **Pitch shift:** random shift in `+/-2 semitones`, implemented by
   resampling by `2^(semitones/12)` and time-stretching back to the original
   duration with overlap-add (OLA).

The pitch shifter is a working Sprint 1 stub. For exact octaves the resampled
length is an integer multiple, so a simple trim/pad is exact; this avoids OLA
sidebands. Sprint 2 can replace the general OLA path with a phase vocoder.

---

## 4. Dataset preparation — technique and logic

### 4.1 Source selection

**Noise (UrbanSound8K):**

- Read `UrbanSound8K.csv` with the original column names.
- Exclude `street_music` and `children_playing` because they contain music or
  speech-like content. The remaining 8 classes are treated as noise:
  air conditioner, car horn, dog bark, drilling, engine idling, gun shot,
  jackhammer and siren.
- Use the `fold` column to assign the split. Fold numbers are part of the
  dataset design, so no random split is needed.

**Music (GTZAN):**

- Use all `*.wav` files under `genres_original/<genre>/`.
- There are 1000 tracks; one is unreadable and is skipped.
- Take **one random 3 s segment per selected track**. This maximizes track
  diversity under the 900-clip cap and keeps every track in exactly one split.

**Speech (LibriSpeech dev-clean):**

- Use all `*.flac` files under `dev-clean/<speaker>/<chapter>/`.
- Parse the speaker id from the filename prefix, e.g.
  `84-121123-0000.flac` belongs to speaker `84`.
- Split whole speakers, not individual utterances, to prevent speaker leakage.

### 4.2 Split-first rule

The most important rule is:

> **Assign a source file (or a whole speaker) to a split before cutting any
> 3 s segment.**

This guarantees that all segments from one source stay in the same split. If
segmentation happened first and splitting second, the same recording could
appear in train and test, and the model would be evaluated on data it has
already seen.

### 4.3 Split definitions

| Class | Split unit | Train | Validation | Test |
|---|---|---|---|---|
| Noise | UrbanSound8K fold | folds 1–7 | folds 8–9 | fold 10 |
| Music | GTZAN track | 70% of tracks | 15% | 15% |
| Speech | LibriSpeech speaker | 28 of 40 speakers | 6 of 40 | 6 of 40 |

The 70/15/15 ratios produce clean clip targets of **630 / 135 / 135** per
class:

```
targets = round([0.70 0.15 0.15] * 900) = [630 135 135]
```

The third target is recomputed as `900 - 630 - 135` so the total is exact.

### 4.4 Noise algorithm

For each split:

1. Select the source rows whose fold belongs to that split.
2. Shuffle the source rows with the seeded RNG.
3. Walk through the shuffled rows:
   - if the clip is at least 3 s, choose a random start in
     `[0, duration - 3]` and cut a 3 s segment;
   - if the clip is shorter than 3 s, call `concat_short` with a candidate
     pool restricted to the **same UrbanSound class and the same fold**.
4. Normalize and write the clip.
5. If the row is in train, create and write one augmented copy.
6. Stop when the split target is reached.

Restricting concatenation to the same class and fold has two effects:

- the split remains fold-pure (no source crosses splits);
- the joined clip stays acoustically homogeneous (for example, only dog barks
  are joined with dog barks).

### 4.5 Music algorithm

1. Collect all GTZAN tracks and shuffle them with seed 42.
2. Assign whole tracks to train / validation / test using 70/15/15:
   700 / 150 / 150 tracks.
3. Within each split, shuffle the tracks again.
4. For each selected track:
   - read the true duration with `audioinfo`;
   - if shorter than 3 s, skip with a warning (not expected for GTZAN);
   - choose a random start in `[0, duration - 3]`;
   - cut exactly 3 s;
   - normalize, write, and (train only) augment.
5. Stop at 630 / 135 / 135 clips.

The unreadable `jazz.00054.wav` is skipped by the read guard. Because the cap
is 900 out of 999 readable tracks, the target is still reached exactly.

Result: **900 different tracks** are used, one clip each. No track appears in
more than one split.

### 4.6 Speech algorithm

1. List all FLAC utterances and parse each speaker id.
2. Collect the 40 unique speakers and shuffle them with seed 42.
3. Assign **whole speakers** 70/15/15: 28 train, 6 validation, 6 test.
4. Within each split, gather all utterances of that split’s speakers and
   shuffle them.
5. Walk through the utterances:
   - if the utterance is at least 3 s, choose a random start and cut 3 s;
   - if it is shorter than 3 s, call `concat_short` with the pool of utterances
     from the **same split**.
6. Normalize, write, and (train only) augment; stop at 630 / 135 / 135.

Speech concatenation may join different speakers from the same split. This is
allowed by the decision (“same split” is the requirement); the source-file list
keeps the provenance of every joined utterance. If the team prefers
same-speaker joins, that would be a new decision and a new Change log row.

### 4.7 Short-clip concatenation (`concat_short`)

The rule is: join short sources until the clip reaches 3 s, but never rely on
more than 25% zero padding.

```
x = first short clip
while length(x) < 48000 - 0.25*48000   (36000 samples = 2.25 s)
    pick a random unused source from the allowed pool
    append only as many samples as still needed
    remember the source filename
end
if length(x) < 48000
    zero-pad the remainder
end
trim to exactly 48000 samples
```

Safety limits:

- `cfg.concat_max_attempts = 100` prevents an infinite loop.
- If the unused pool is empty, the algorithm may reuse sources from the same
  allowed group; this only happens for very small groups.
- The 25% limit means a joined clip is at least 2.25 s of real audio before any
  padding.

For a concatenated clip, `labels.csv` stores every source filename separated by
`;`, for example:

```
2902-9008-0008.flac;1993-147149-0021.flac
```

This lets the leakage test inspect every part of the clip.

### 4.8 Normalization, writing and file layout

For every clean clip:

1. Subtract the mean.
2. Divide by the peak absolute value, so the peak is 1.
3. Before writing, scale to **0.99** so `audiowrite` never clips.
4. Write a 16 kHz mono WAV.

File layout:

```
data/processed/clips/<class>/<split>/<class>_<split>_<index>_aug<0|1>.wav
data/processed/clips/noise/<split>/fold<N>/noise_<split>_<index>_aug<0|1>.wav
```

Examples:

```
data/processed/clips/speech/train/speech_train_00001_aug0.wav
data/processed/clips/speech/train/speech_train_00001_aug1.wav
data/processed/clips/noise/test/fold10/noise_test_00135_aug0.wav
```

### 4.9 Augmentation logic

For each clean training clip, exactly one augmented copy is written:

- random gain in `+/-6 dB`;
- random circular shift in `+/-0.5 s`;
- random pitch shift in `+/-2 semitones`.

Validation and test never receive augmented rows. The augmented copy is written
with the same source file, class, split and segment start, but `aug = 1`.

### 4.10 Leakage guarantees

The design guarantees:

1. **No source file in two splits.** Music tracks and speech utterances are
   assigned to a split before segmentation; noise sources are assigned by fold.
2. **No speaker in two splits.** Whole LibriSpeech speakers are shuffled and
   assigned, not individual utterances.
3. **No file name duplicated in `labels.csv`.** Every generated clip has a
   unique path.
4. **No augmented row outside train.** Checked by the test suite.
5. **Noise fold purity.** Every noise row’s filepath contains exactly the fold
   that matches its split.

`tests/sprint1/test_labels_split.m` checks all of these on the real file.

### 4.11 Final counts and distributions

Clean clips:

| Class | Train | Validation | Test | Total |
|---|---:|---:|---:|---:|
| Speech | 630 | 135 | 135 | 900 |
| Music | 630 | 135 | 135 | 900 |
| Noise | 630 | 135 | 135 | 900 |
| **Total** | **1890** | **405** | **405** | **2700** |

Augmented copies (train only): **1890**. Total `labels.csv` rows: **4590**.
Processed WAV files: **4590** (train folders contain 1260 each = 630 clean +
630 augmented; val/test contain 135 each).

Source usage:

| Class | Clean clips | Concatenated clean clips | Unique source files |
|---|---:|---:|---:|
| Speech | 900 | 25 | 925 |
| Music | 900 | 0 | 900 |
| Noise | 900 | 140 | 1074 |

Concatenation detail:

| Class | Train concat | Val concat | Test concat | Total |
|---|---:|---:|---:|---:|
| Speech | 17 | 8 | 0 | 25 |
| Noise | 103 | 19 | 18 | 140 |
| Music | 0 | 0 | 0 | 0 |
| **Total** | **120** | **27** | **18** | **165** |

Across all 165 concatenated clips, the number of source files per clip is:

- minimum: **2**
- median: **2**
- maximum: **5**

Unique source files per split:

| Class | Train | Validation | Test |
|---|---:|---:|---:|
| Speech | 647 | 143 | 135 |
| Music | 630 | 135 | 135 |
| Noise | 763 | 157 | 154 |

Noise source-class usage among selected clean clips (source-file
occurrences):

| UrbanSound class | Occurrences |
|---|---:|
| air_conditioner | 131 |
| car_horn | 93 |
| dog_bark | 176 |
| drilling | 160 |
| engine_idling | 137 |
| gun_shot | 87 |
| jackhammer | 149 |
| siren | 141 |

Music genre usage among the 900 selected tracks:

| Genre | Clips | Genre | Clips |
|---|---:|---|---:|
| blues | 91 | jazz | 86 |
| classical | 92 | metal | 84 |
| country | 93 | pop | 88 |
| disco | 98 | reggae | 90 |
| hiphop | 87 | rock | 91 |

Speech speakers: **28 train / 6 validation / 6 test**. No speaker crosses a
split.

Segment-start ranges (non-concatenated clips, seconds):

| Class | Count | Min | Median | Max |
|---|---:|---:|---:|---:|
| Speech | 875 | 0.00 | 1.09 | 23.66 |
| Music | 900 | 0.01 | 13.33 | 27.00 |
| Noise | 760 | 0.00 | 0.48 | 1.00 |

### 4.12 `labels.csv` schema

| Column | Type | Meaning |
|---|---|---|
| `filepath` | text | Path to the processed WAV, relative to the project root |
| `source_file` | text | Original source filename; `;`-separated when concatenated |
| `class` | text | `speech`, `music` or `noise` |
| `split` | text | `train`, `val` or `test` |
| `segment_start_s` | number | Start of the 3 s segment in the source (0 for concatenated clips) |
| `aug` | 0/1 | 0 = clean, 1 = augmented training copy |

Example rows (the real file uses Windows backslashes):

```
filepath,source_file,class,split,segment_start_s,aug
data\processed\clips\speech\train\speech_train_00001_aug0.wav,8842-302201-0004.flac,speech,train,3.60614092698826,0
data\processed\clips\speech\train\speech_train_00001_aug1.wav,8842-302201-0004.flac,speech,train,3.60614092698826,1
data\processed\clips\speech\train\speech_train_00002_aug0.wav,2902-9008-0008.flac;1993-147149-0021.flac,speech,train,0,0
```

### 4.13 `features.mat` schema

`scripts/s02_extract_features.m` saves:

| Variable | Size / type | Meaning |
|---|---|---|
| `X` | 4590 x 63 double | Feature matrix |
| `y` | 4590 x 1 categorical | Class labels in order `speech, music, noise` |
| `split` | 4590 x 1 cellstr | `train`, `val` or `test` |
| `source_file` | 4590 x 1 cellstr | Original source(s); `;`-separated for concatenated clips |
| `filepath` | 4590 x 1 cellstr | Processed WAV path |
| `aug` | 4590 x 1 double | 0 = clean, 1 = augmented |
| `feature_names` | 1 x 63 cellstr | Human-readable feature names |
| `config_snapshot` | struct | Full `config()` used for the run |

Sanity check on the generated file: all 4590 x 63 values are finite; the
observed feature range is approximately **-111.46 to 4419.63** (the high end is
spectral centroid in Hz; the low end is an MFCC coefficient).

---

## 5. Repository preparation and reproducibility pipeline

### 5.1 `startup.m` — path setup

`startup.m` adds only code folders:

```
project root (config.m)
src/ (and subfolders)
scripts/
tests/ (and helpers, golden)
demo/
```

It deliberately does **not** use `addpath(genpath(pwd))`, because that would
also add `data/raw/` and `data/processed/clips/` with thousands of audio files.
The earlier version did exactly that, which produced “removed from MATLAB path”
warnings during dataset rebuilds and slowed every MATLAB command. The change is
documented in the implementation changelog.

### 5.2 `config.m` — one source of tunables

`config.m` returns a struct with every number and path:

- audio: `fs`, `clip_len`, `clip_samples`, `max_zero_pad_fraction`;
- framing: `frame_ms`, `hop_ms`, `frame_len`, `hop_len`, `window`, `nfft`,
  `eps`, `zcr_threshold`;
- MFCC: `n_mels`, `n_mfcc`, mel constants, `mfcc_drop_c0`, `delta_window`;
- filter: `use_filter`, `bp_order`, `bp_low_hz`, `bp_high_hz`;
- pitch (future): frame/hop, search range, voicing thresholds;
- features/classes: `N_FEATURES`, `classes`, `feature_names`;
- seed and augmentation ranges;
- dataset sizes and split rules;
- dataset paths and generated artifact paths;
- model/noise settings for Sprint 2/3.

`test_config.m` checks that the critical fields exist and that the core values
match `DECISIONS.md`.

### 5.3 Tests and golden vector

- `tests/run_sprint.m` runs `runtests('tests/sprintN')` and asserts that every
  test passed.
- Each Sprint 1 module has a function-based test file.
- `tests/helpers/make_tone.m` creates sine waves at any frequency, duration and
  sample rate.
- `tests/helpers/make_wav.m` writes a temporary WAV, including stereo files.
- `tests/helpers/make_fixed_clip.m` creates a deterministic three-tone clip for
  the golden test.
- `tests/golden/golden_features.mat` stores the golden 1 x 63 vector. The test
  compares with absolute tolerance `1e-9`. The human still needs to review and
  commit the golden file.

### 5.4 Reproducibility rules

1. `rng(cfg.seed)` with seed 42 at the start of every script.
2. Splits are created from seeded `randperm`, so the same MATLAB version gives
   the same splits.
3. The golden vector catches accidental changes to the feature pipeline.
4. Unit tests use synthetic signals, so they do not depend on the large
   datasets.
5. The dataset builder starts by deleting `data/processed/clips/`, so stale
   clips from an old run cannot survive.
6. Unreadable files are skipped with a warning; the builder does not crash.
7. Every `.m` file passed `checkcode` with zero messages.

### 5.5 Generated artifacts

| Artifact | Path | Size | Status |
|---|---|---:|---|
| Clip index | `data/labels.csv` | 516,642 bytes | Generated, 4590 rows |
| Feature matrix | `data/features.mat` | 8,458,526 bytes | Generated, 4590 x 63 |
| Processed clips | `data/processed/clips/` | 420.4 MB, 4590 WAV | Generated |
| Golden vector | `tests/golden/golden_features.mat` | 685 bytes | Generated, human review pending |
| Waveforms/spectra | `results/figures/sprint1_waveforms_spectra.png` | 225,061 bytes | Generated |
| Filter response | `results/figures/sprint1_filter_response.png` | 97,175 bytes | Generated |
| Before/after filtering | `results/figures/sprint1_filter_before_after.png` | 103,049 bytes | Generated |

`data/raw/` and `data/processed/` are excluded from version control by
`.gitignore`. `labels.csv` and `features.mat` are below the 50 MB rule.

### 5.6 Rebuild from scratch

From MATLAB, in the project root:

```matlab
startup
s01_build_dataset          % builds labels.csv and all processed clips
s02_extract_features       % builds features.mat
make_report_figures        % optional: rebuilds the three report figures
run_sprint(1)              % final gate: 39 tests, 0 failed, 0 incomplete
```

For a quick smoke test without touching the full dataset:

```matlab
startup
s01_build_dataset(true)    % 20 clips per class
s02_extract_features
runtests('tests/sprint1/test_labels_split.m')
```

The full `s01` run takes several minutes because it writes 4590 WAV files. The
`s02` run took **116 s** on the development machine.

---

## 6. Per-file functionality and standing

### 6.1 Root files

| File | Functionality | Standing |
|---|---|---|
| `README.md` | Project overview, MATLAB version, toolbox table, run order, folder map, Sprint 1 status | Updated for Sprint 1 |
| `DECISIONS.md` | Single source of truth: rules, pipeline contract, data/model/noise decisions, repo layout, Change log | Maintained; Sprint 1 rows added |
| `CHECKLIST.md` | Sprint tasks, test specifications, exit artifacts | Sprint 0 and Sprint 1 agent tasks ticked |
| `config.m` | All tunable parameters and paths | Implemented; `test_config.m` passes |
| `startup.m` | Adds only code folders to the MATLAB path | Implemented; verified manually |
| `.gitignore` | Ignores `data/raw/`, `data/processed/`, `*.asv` | Implemented |

### 6.2 `src/` — implemented in Sprint 1

| File | Functionality | Input → output | Standing | Covering tests |
|---|---|---|---|---|
| `load_audio.m` | Read, mono, resample to 16 kHz, fix to 48000 samples, remove DC, peak normalize, silence-safe | path, cfg → x, fs | Implemented | `test_load_audio.m` (5) |
| `design_filters.m` | Butterworth 80–7000 Hz band-pass as SOS; also low-pass/high-pass designs for figures | cfg → struct `f` | Implemented | `test_filters.m` (4) |
| `apply_bandpass.m` | Zero-phase forward-backward `sosfilt` with reflection padding | x, cfg → y (same length) | Implemented | `test_filters.m` |
| `frame_signal.m` | Cut a signal into 400-sample frames with 160-sample hop | x, cfg → 298 x 400 matrix | Implemented | Indirect via MFCC/frame tests |
| `frame_features.m` | Per-frame ZCR, RMS, log energy, power-weighted spectral centroid | x, cfg → struct of 298 x 1 vectors | Implemented | `test_frame_features.m` (3) |
| `hz2mel.m` | Hz to mel: `2595*log10(1+f/700)` | Hz → mel | Implemented | `test_mfcc_custom.m` |
| `mel2hz.m` | Mel to Hz (inverse) | mel → Hz | Implemented | `test_mfcc_custom.m` |
| `mel_filterbank.m` | 40 triangular mel filters, 0–8000 Hz, each peak 1 | cfg → 40 x 257 matrix | Implemented | `test_mfcc_custom.m` |
| `mfcc_custom.m` | Framing, Hamming, FFT, mel, log, DCT-II, drop c0; returns c1..c13 | x, cfg → 298 x 13 | Implemented | `test_mfcc_custom.m` (6) |
| `pitch_shift.m` | Resample by semitone factor + OLA time-stretch; exact octave shortcut | x, semitones, cfg → y | Implemented (Sprint 1 stub) | `test_augment.m` |
| `augment.m` | Random gain, circular shift, pitch shift; optional exact values for tests | x, cfg → y | Implemented | `test_augment.m` (5) |
| `extract_features.m` | Normalize, optional band-pass, MFCC + deltas + frame stats, assemble 63-vector; entries 61–63 are zeros with `% TODO sprint2` | x, cfg → 1 x 63 | Implemented | `test_extract_features.m` (6) |

### 6.3 `src/` — future placeholders

These files currently contain only explanatory comments and `TODO sprintN`
markers. They are **not callable functions yet**.

| File | Planned functionality | Target sprint |
|---|---|---|
| `pitch_autocorr.m` | Autocorrelation pitch, 40 ms frames, 60–500 Hz, voicing rule | Sprint 2 |
| `pitch_cepstrum.m` | Cepstrum pitch for the report comparison | Sprint 2 |
| `train_models.m` | SVM baseline + MLP, train-only standardization, save model struct | Sprint 2 |
| `predict_clip.m` | Predict label and confidence from one clip | Sprint 2 |
| `metrics.m` | Accuracy, confusion matrix, per-class precision/recall/F1 | Sprint 2 |
| `noise_models.m` | Gaussian, Rayleigh and Nakagami-m unit-variance generators | Sprint 3 |
| `add_noise.m` | Scale noise to an exact target SNR and add it | Sprint 3 |

### 6.4 `scripts/`

| File | Functionality | Standing |
|---|---|---|
| `s01_build_dataset.m` | Build `labels.csv` and all processed clips; optional `true` for tiny mode | Implemented; `test_labels_split.m` passes |
| `s02_extract_features.m` | Run `extract_features` over every label row; `parfor` when available; save `features.mat` | Implemented; generated 4590 x 63 |
| `make_report_figures.m` | Generate the three Sprint 1 report figures | Implemented; 3 PNGs generated |
| `s03_train.m` | Train SVM/MLP and save `models/classifier.mat` | Placeholder, Sprint 2 |
| `s04_evaluate.m` | Clean test metrics and confusion matrices | Placeholder, Sprint 2 |
| `s05_noise_robustness.m` | Accuracy vs SNR for all noise models | Placeholder, Sprint 3 |
| `run_all.m` | Run s01..s05 with a tiny flag | Placeholder, Sprint 3 |

`s01_build_dataset.m` contains local helpers:

| Helper | What it does |
|---|---|
| `split_targets` | Computes 630/135/135 targets with the remainder in test |
| `add_class_rows` | Dispatches to the music/speech/noise builders |
| `add_music_rows` | GTZAN track-level split and one segment per track |
| `add_speech_rows` | LibriSpeech speaker-level split and utterance handling |
| `add_noise_rows` | UrbanSound8K fold split and class/fold-pure concatenation |
| `concat_short` | Joins short sources until 2.25 s of real audio, then pads at most 25% |
| `segment_clip` | Cuts a 3 s slice starting at a random time |
| `read_source` | Reads mono at 16 kHz **without** fixing the length |
| `add_clip_rows` | Normalizes, writes clean clip, writes train-only augmented copy |
| `write_clip` | Writes a 0.99-peak WAV into the class/split/fold folder |
| `make_row` | Builds one `labels.csv` row |
| `base_name` | Returns filename with extension |
| `speaker_id` | Extracts the LibriSpeech speaker id from the filename prefix |

### 6.5 `tests/`

| File | Tests | What it proves |
|---|---:|---|
| `run_sprint.m` | — | Runs a sprint folder and asserts all tests passed |
| `helpers/make_tone.m` | — | Deterministic sine generator at any fs/duration |
| `helpers/make_wav.m` | — | Temporary WAV writer, mono or stereo |
| `helpers/make_fixed_clip.m` | — | Deterministic three-tone clip for the golden test |
| `sprint1/test_config.m` | 2 | Required config fields and core values |
| `sprint1/test_load_audio.m` | 5 | Stereo resample, length, peak/mean, silence, trimming, missing file |
| `sprint1/test_filters.m` | 4 | Magnitude response, passband/hum rejection, stability, length |
| `sprint1/test_frame_features.m` | 3 | 440 Hz ZCR/RMS/centroid, white-noise statistics, silence finiteness |
| `sprint1/test_mfcc_custom.m` | 6 | Shape, determinism, mel round trip, filterbank shape, tone separation, optional cross-check |
| `sprint1/test_augment.m` | 5 | Gain, circular shift, +12/−12 semitones, seed repeatability |
| `sprint1/test_extract_features.m` | 6 | Shape/finiteness, determinism, amplitude invariance, filter flag, zero pitch entries, golden vector |
| `sprint1/test_labels_split.m` | 8 | Class set, unique paths, source leakage, speaker leakage, folds, train-only aug, caps/balance, files exist |

### 6.6 Other folders

| Path | Contents | Standing |
|---|---|---|
| `demo/classify_audio.m` | Planned single-file classifier | Placeholder, Sprint 3 |
| `demo/samples/` | Planned 8–10 demo clips | Empty (`.gitkeep`) |
| `models/` | Planned `classifier.mat` | Empty (`.gitkeep`) |
| `results/figures/` | Three Sprint 1 PNGs | Generated |
| `results/tables/` | Planned Sprint 2/3 metrics | Empty (`.gitkeep`) |
| `docs/theory_notes.md` | Theory skeleton for the viva | `[HUMAN]`, sections still TODO |
| `report/` | Report sources | Empty (`.gitkeep`) |
| `tests/sprint2/`, `tests/sprint3/` | Future test folders | Empty (`.gitkeep`) |

### 6.7 Viva one-liners

- **`config.m`** — “One struct holds every number, path and flag, so there are
  no magic numbers anywhere else.”
- **`load_audio.m`** — “Read, mono, resample, cut/pad to 3 s, remove DC, peak
  normalize.”
- **`design_filters.m`** — “Butterworth 80–7000 Hz band-pass, converted to
  second-order sections for numerical stability.”
- **`apply_bandpass.m`** — “Run the filter forward and backward so phase
  cancels; reflection padding protects the edges.”
- **`frame_signal.m`** — “Cut the 3 s clip into 298 frames of 400 samples with a
  160-sample hop.”
- **`frame_features.m`** — “Per frame: ZCR, RMS, log energy and spectral
  centroid.”
- **`hz2mel.m` / `mel2hz.m`** — “Convert between Hz and the perceptual mel
  scale.”
- **`mel_filterbank.m`** — “40 triangles spaced in mel, each peaking at 1.”
- **`mfcc_custom.m`** — “Hamming, FFT, mel, log, DCT-II, drop c0, keep 13
  coefficients.”
- **`pitch_shift.m`** — “Resample to change pitch, then time-stretch back to the
  same length.”
- **`augment.m`** — “Random gain, circular shift and pitch shift, training data
  only.”
- **`extract_features.m`** — “The only place that assembles the 63-value
  vector.”
- **`s01_build_dataset.m`** — “Split whole sources first, then cut 3 s
  segments; join short clips inside the same split.”
- **`s02_extract_features.m`** — “Run `extract_features` over every label row
  and save `features.mat`.”
- **`make_report_figures.m`** — “Read existing data and draw the three report
  figures.”

---

## 7. Test coverage and final results

### 7.1 What the 39 tests cover

| Test file | Count | Key assertions |
|---|---:|---|
| `test_config.m` | 2 | Required fields exist; fs 16000, 3 s, 63 features, 400/160/512/40/13, seed 42, band edges 80/7000, order 4 |
| `test_load_audio.m` | 5 | 44.1 kHz stereo → 48000 x 1; peak ≤ 1 and mean ≈ 0; silence → zeros; 5 s tone trimmed and 440 Hz preserved; missing file raises `load_audio:fileNotFound` |
| `test_filters.m` | 4 | 20 Hz ≥ 30 dB below 1 kHz; 100 Hz within 1 dB; 1 kHz RMS ratio in [0.98, 1.02]; 20 Hz RMS < 5%; poles inside unit circle; impulse finite; length preserved |
| `test_frame_features.m` | 3 | 440 Hz ZCR = 2f/fs ± 0.005; RMS = 0.7071 ± 0.01; centroid 440 ± 30 Hz; white-noise ZCR in [0.45, 0.55]; centroid ≈ 4000 ± 400 Hz; silence finite |
| `test_mfcc_custom.m` | 6 | 298 x 13 finite; two calls identical; mel round trip ≤ 1e-6; 40 non-negative rows, peak 1, monotone centers; 300 vs 3000 Hz distance > 1; optional Audio Toolbox cross-check never fails |
| `test_augment.m` | 5 | 3 dB gain within 0.1 dB; circular shift preserves length and sorted magnitudes; +12 → 880 Hz ± 5%; −12 → 220 Hz ± 5%; same seed repeats |
| `test_extract_features.m` | 6 | 1 x 63 finite for tone/noise/silence; deterministic; amplitude invariance 1e-6; filter changes hum features and reduces hum effect < 5%; entries 61–63 are zero; golden vector within 1e-9 |
| `test_labels_split.m` | 8 | Only three classes; unique filepaths; no source crosses splits; no speaker crosses splits; noise folds match split; aug only in train; per-class caps and 10% balance; every file exists |

### 7.2 Test-driven corrections (no test was weakened)

| Problem found | Correction | Test intent changed? |
|---|---|---|
| `freqz(sos, gain, ...)` was parsed as an SOS/denominator pair | Test now calls `freqz(sos, ...)` and multiplies by the gain | No; same magnitude check |
| Spectral centroid of a 440 Hz tone was 581 Hz with magnitude weighting | Code now uses the power spectrum (`|X|^2`) | No; target stayed 440 ± 30 Hz |
| Amplitude invariance failed by ~3e-5 on ZCR due to sign flips at zero | Added `cfg.zcr_threshold = 1e-11` and ignored numerical zeros | No; tolerance stayed 1e-6 |
| `left:center - left` was parsed as a colon range | Wrapped as `((left:center) - left)` | No |
| −12 semitone pitch shift produced a 240 Hz OLA sideband | Exact octaves use direct trim/pad; general shifts use OLA | No; target stayed 220 Hz ± 5% |
| `filtfilt(sos, g, x)` treated the SOS matrix as numerator `b` and gave RMS gain ≈ 426 | Padded forward-backward `sosfilt` (the correct SOS zero-phase form) | No; passband ratio stayed [0.98, 1.02] |
| `labels.csv` string array was 3 x 1 vs 1 x 3 in the class check | Transposed the actual value | No |
| Figure script added a row vector to a column vector (17.2 GB request) | `t = t(:)` before addition | No |
| `audiowrite` clipped augmented clips | Normalize to 0.99 before writing | No; features are gain-invariant |
| `genpath(pwd)` added data folders to the MATLAB path | `startup.m` adds only code folders | No test impact |

### 7.3 Final gate output

```
39 passed, 0 failed, 0 incomplete
41 .m files checked by checkcode, 0 messages
```

`run_sprint(1)` was run after the final code and documentation edits and passed.

---

## 8. Changelog

### 8.1 Decision changes recorded in `DECISIONS.md`

These are the authoritative decision rows. `DECISIONS.md` section 7 remains the
single source of truth.

| Date | Change | Reason |
|---|---|---|
| 2026-12-10 | Initial version | Project kickoff |
| 2026-12-10 | Sprint 0 bootstrap; data not yet present; paths initially unverified | Human Kaggle download had not happened when the repo was inspected |
| 2026-12-11 | UrbanSound8K paths changed to `data/raw/Urban8KSounds/fold1..fold10` and CSV at dataset root | Actual Kaggle extraction has no `audio/` or `metadata/` subfolder |
| 2026-12-11 | GTZAN path changed to `data/raw/GTZAN` | Extracted folder is uppercase |
| 2026-12-11 | Speech dataset chosen as LibriSpeech dev-clean; path `data/raw/LibriSpeech/dev-clean` | This is the speech corpus that was downloaded |
| 2026-12-11 | Dataset notes filled with verified counts, sample rates and the corrupt GTZAN file | Sprint 0 data verification |
| 2026-12-11 | Short noise clips (< 3 s) concatenate random clips from the same class and same fold, seeded, until 3.0 s; 25% zero-pad limit | UrbanSound8K clips are 0.05–4.04 s; same fold preserves the split |
| 2026-12-11 | LibriSpeech split changed from file-level to speaker-level (28/6/6 of 40 speakers); music stays file-level | Prevent speaker leakage |
| 2026-12-11 | `labels.csv` `source_file` for concatenated clips is a semicolon-separated list of every source; `features.mat` also stores `filepath` and `config_snapshot` | A joined clip has several sources; one filename would hide provenance |
| 2026-12-11 | Band-pass stays zero-phase but uses forward-backward `sosfilt` with reflection padding instead of `filtfilt` | `filtfilt(sos, g, x)` passed an SOS matrix as numerator `b` and gave RMS gain ≈ 426; the implementation is kept because `sosfilt` uses the stable SOS form |

### 8.2 Implementation changelog

Chronological summary of the work done in Phase 0 and Sprint 1. Dates are
2026-12-10 for the bootstrap and 2026-12-11 for Sprint 1.

| # | Area | Change | Reason / evidence |
|---:|---|---|---|
| 1 | Repository | Created the full folder skeleton from `DECISIONS.md` section 6, including `src/`, `scripts/`, `demo/`, `models/`, `tests/`, `results/`, `docs/`, `report/` | Phase 0 task |
| 2 | Repository | Added `.gitignore` for `data/raw/`, `data/processed/`, `*.asv` | Keep datasets and autosaves out of version control |
| 3 | Repository | Added the initial README with MATLAB R2024b and the toolbox table | Phase 0 task |
| 4 | Config | Wrote `config.m` with all audio, framing, MFCC, filter, pitch, feature, augmentation, split, path and model settings | Single source of tunables |
| 5 | Tests | Added `tests/run_sprint.m`, `make_tone.m`, `make_wav.m` | Sprint 0 test harness |
| 6 | Data inspection | Verified 8732 UrbanSound8K files, 1000 GTZAN files, 2703 LibriSpeech FLAC files; recorded sample rates, durations, folds, genres and the corrupt GTZAN file | Dataset notes |
| 7 | Paths | Corrected the three dataset paths in `config.m` after inspection | Real Kaggle layout |
| 8 | Startup | Added `startup.m` for path setup | One command per session |
| 9 | Data decision | Added same-class/same-fold concatenation for short noise clips | Short UrbanSound8K clips |
| 10 | Data decision | Changed speech split to whole-speaker 70/15/15 | Prevent speaker leakage |
| 11 | Features | Implemented `load_audio.m` and 5 tests | Loading contract |
| 12 | Features | Implemented `design_filters.m` / `apply_bandpass.m` and 4 tests | Band-pass contract |
| 13 | Filter fix | Discovered `filtfilt(sos, g, x)` gave RMS gain ≈ 426 because an SOS matrix was passed as `b`; kept reflection-padded forward-backward `sosfilt`; logged the corrected diagnosis | Valid SOS filtering |
| 14 | Features | Implemented `frame_signal.m`, `frame_features.m` and 3 tests | Time/spectrum statistics |
| 15 | Feature fix | Changed the spectral centroid to power weighting (581 Hz → ≈440 Hz for a 440 Hz tone) | Test accuracy |
| 16 | Feature fix | Added `zcr_threshold = 1e-11` and zero-ignoring ZCR to make the feature gain-invariant | Amplitude invariance |
| 17 | MFCC | Implemented `hz2mel.m`, `mel2hz.m`, `mel_filterbank.m`, `mfcc_custom.m` and 6 tests | MFCC from scratch |
| 18 | MFCC fix | Fixed the `left:center - left` colon/subtraction parsing bug | MATLAB syntax |
| 19 | Augmentation | Implemented `pitch_shift.m` (resample + OLA, octave shortcut) and `augment.m`; 5 tests | Augmentation contract |
| 20 | Augmentation fix | Exact octaves now trim/pad directly to avoid a 240 Hz OLA sideband at −12 semitones | Test accuracy |
| 21 | Features | Implemented `extract_features.m` with the fixed 63-value order; entries 61–63 are zero with `% TODO sprint2` | Single feature assembly point |
| 22 | Golden | Added `make_fixed_clip.m` and generated `tests/golden/golden_features.mat` | Regression protection |
| 23 | Dataset builder | Implemented `s01_build_dataset.m` with split-first segmentation, per-class algorithms, concatenation, augmentation and labels | Sprint 1 core |
| 24 | Dataset builder | Added an optional `true` argument for tiny mode (20 clips/class) | Fast smoke test |
| 25 | Dataset builder | Changed segment starts from whole seconds to continuous `rand*(duration−3)` | More diverse segments |
| 26 | Dataset builder | Preserved UrbanSound8K CSV headers with `VariableNamingRule='preserve'` | Avoid renamed columns |
| 27 | Dataset builder | Normalized written clips to 0.99 peak | Avoid `audiowrite` clipping warnings |
| 28 | Dataset builder | Stored semicolon-separated source lists for concatenated clips | Provenance and leakage checking |
| 29 | Split test | Implemented `test_labels_split.m` with 8 checks, including the speaker-leak check | `[DATA]` gate |
| 30 | Split test fix | Fixed the class-list orientation (3 x 1 vs 1 x 3) | Test correctness |
| 31 | Features script | Implemented `s02_extract_features.m` with `parfor` and serial fallback; saved `features.mat` | Sprint 1 artifact |
| 32 | Features script | Changed `y` to categorical in the fixed class order; added `config_snapshot` | Match `DECISIONS.md` |
| 33 | Full build | Ran `s01_build_dataset` on the real data: 900 clean clips/class, 630/135/135, 4590 rows, 140 concatenated noise clips, 25 concatenated speech clips | Final counts |
| 34 | Features run | Ran `s02_extract_features` on 4590 clips in 116 s; X is 4590 x 63 and finite | Final artifact |
| 35 | Figures | Added and ran `make_report_figures.m`; generated the three PNGs | Report support |
| 36 | Figures fix | Fixed row/column implicit expansion in the 20 Hz + 7.5 kHz figure | Runtime error |
| 37 | Docs | Updated `DECISIONS.md` Dataset notes with final counts, concatenation counts, speaker counts and runtime | Report requirement |
| 38 | Docs | Updated `CHECKLIST.md` Sprint 1 agent tasks and the filter wording | Accurate status |
| 39 | Docs | Rebuilt the README from the Sprint 0 stub to Sprint 1 status, run order and artifacts | Handoff |
| 40 | Path fix | Changed `startup.m` from `genpath(pwd)` to code-only folders | Avoid adding thousands of data folders |
| 41 | Quality | Ran `checkcode` on all 41 `.m` files; removed obsolete suppressions and an unused variable | Zero messages |
| 42 | Docs | Fixed stale references to `filtfilt`, the `y` type and `load_audio` padding; corrected the filter diagnosis in the Change log | Documentation accuracy |

### 8.3 Documentation changes

| File | Change |
|---|---|
| `DECISIONS.md` | Added Sprint 1 Dataset notes and four Change log rows (noise concat, speaker split, source-file schema, filter implementation) |
| `CHECKLIST.md` | Ticked all eight Sprint 1 agent tasks; updated the filter task to the padded forward-backward implementation |
| `README.md` | Added run order, tiny mode, figure script, `startup` path explanation, Sprint 1 status and artifact list, and a link to this document; removed the Sprint 0 stub status |
| `docs/theory_notes.md` | Updated the filter section to describe the forward-backward `sosfilt` |
| `docs/PHASE0_SPRINT1.md` | This complete documentation and changelog |

### 8.4 Open items at the end of Sprint 1

| Item | Owner | Status |
|---|---|---|
| Review and commit the golden feature vector | HUMAN | Pending |
| Review the three generated figures and use them in the report | HUMAN | Pending |
| Write `docs/theory_notes.md` sections | HUMAN | Pending |
| Implement pitch, classifier and evaluation | Agent / Sprint 2 | Not started |
| Implement noise robustness, demo and packaging | Agent / Sprint 3 | Not started |

---

## 9. Known limitations and design notes

1. **One music segment per track.** GTZAN tracks are about 30 s, so each could
   yield about 10 segments. The builder takes one random 3 s segment per
   selected track to maximize track diversity under the 900-clip cap. All
   segments of a track would still stay in one split if the strategy changed.
2. **Speech concatenation may mix speakers.** The decision requires the same
   split, not the same speaker. The source list preserves every utterance, and
   the split test proves no speaker crosses splits. A same-speaker rule would
   be a new decision.
3. **Pitch features are not implemented yet.** Entries 61–63 are zeros with a
   `% TODO sprint2` comment. This is intentional and tested.
4. **Pitch shift is a Sprint 1 stub.** General semitone shifts use OLA, which
   can introduce artifacts. Sprint 2 may replace it with a phase vocoder.
5. **The band-pass is redesigned on every `apply_bandpass` call.** This is
   simple and fast enough for 4590 clips (116 s total), but it could be cached
   if profiling showed it mattered.
6. **`s01` has a private `read_source`.** It duplicates the mono/resample part
   of `load_audio` because it must not fix the length before concatenation.
   This is deliberate and documented in the source.
7. **No Audio Toolbox cross-check was possible.** The optional MFCC comparison
   skipped cleanly. The core pipeline does not depend on it.
8. **No git repository was initialized.** The workspace is a plain folder. The
   `.gitignore` is ready for when the team initializes one.
9. **Dataset mismatch.** The three classes come from three different corpora,
   not one balanced corpus. This is allowed by the course but must be stated in
   the report as a limitation.
10. **Human tasks remain.** The golden file review, figure review and theory
    notes are intentionally left to the team.

---

## 10. Reproduction commands and expected output

### 10.1 Full rebuild

```matlab
startup
s01_build_dataset
s02_extract_features
make_report_figures
run_sprint(1)
```

Expected:

- `s01`: prints a 9-row summary (3 classes x 3 splits) and
  `Noise clean clips built by concatenation: 140 of 900`.
- `s02`: prints the same summary plus
  `Feature matrix: 4590 x 63`, `Runtime: ~116 s`.
- `make_report_figures`: prints `Figures written to ...`.
- `run_sprint(1)`: table with 39 rows, all `Passed = true`,
  `Failed = false`, `Incomplete = false`.

### 10.2 Tiny smoke test

```matlab
startup
s01_build_dataset(true)
s02_extract_features
runtests('tests/sprint1/test_labels_split.m')
```

Tiny mode uses `cfg.tiny_n_per_class = 20` and produces 14 / 3 / 3 clips per
split and the same structure as the full build.

### 10.3 Individual module tests

```matlab
startup
runtests('tests/sprint1/test_load_audio.m')
runtests('tests/sprint1/test_filters.m')
runtests('tests/sprint1/test_frame_features.m')
runtests('tests/sprint1/test_mfcc_custom.m')
runtests('tests/sprint1/test_augment.m')
runtests('tests/sprint1/test_extract_features.m')
runtests('tests/sprint1/test_labels_split.m')   % [DATA]
```

---

## 11. Appendix — course concepts used

| Concept | Where it appears |
|---|---|
| Sampling and the sampling theorem | `load_audio` resamples every file to 16 kHz; 8 kHz Nyquist limit |
| Fourier transform / spectrum | FFT of each frame; spectral centroid; report figures |
| Windowing and spectral leakage | Periodic Hamming window before the FFT |
| LTI systems and frequency response | Butterworth band-pass; magnitude and phase response |
| Zero-phase filtering | Forward-backward `sosfilt`; phase cancels |
| Filters and stability | SOS form; poles inside the unit circle |
| RMS and energy | Frame-level loudness features |
| Zero-crossing rate | Sign changes per frame; high for noise |
| Spectral centroid | Power-weighted mean frequency |
| Mel scale | `2595*log10(1+f/700)` |
| MFCC | Mel filterbank, log, DCT-II, c1..c13 |
| Delta features | Local regression over ±2 frames |
| Augmentation | Gain, circular shift, resampling-based pitch shift |
| Reproducibility | `rng(42)` and seeded splits |

---

## 12. Appendix — artifact checklist

| Required Sprint 1 artifact | Path | Status |
|---|---|---|
| Clip index | `data/labels.csv` | Present, 4590 rows |
| Feature matrix | `data/features.mat` | Present, 4590 x 63 |
| Golden vector | `tests/golden/golden_features.mat` | Present, human review pending |
| Waveform/spectrum figure | `results/figures/sprint1_waveforms_spectra.png` | Present |
| Filter response figure | `results/figures/sprint1_filter_response.png` | Present |
| Before/after filtering figure | `results/figures/sprint1_filter_before_after.png` | Present |
| README | `README.md` | Present and updated |
| Dataset counts in DECISIONS | `DECISIONS.md` Dataset notes | Present |
| Sprint 1 tests | `tests/sprint1/` | 8 files, 39 tests, all pass |

**Sprint 1 is complete from the agent side. Sprint 2 was not started.**
