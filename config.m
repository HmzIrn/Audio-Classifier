function cfg = config()
%CONFIG  Every tunable setting for the project, in one place.
%
%   cfg = config()
%
%   Rule 1.2 of DECISIONS.md: all tunable numbers live here, so the rest of
%   the code contains no magic numbers. Frequencies are in Hz, times in
%   seconds unless the name ends in _ms or _samples.
%
%   The values come from DECISIONS.md sections 2, 3, 4 and 5. If a decision
%   changes, edit this file and the decision file together.

%% Project location -------------------------------------------------------
% Folder that contains this file. All paths are built from it, so scripts
% work no matter which folder MATLAB is started from.
cfg.root = fileparts(mfilename('fullpath'));

%% Audio and sampling -----------------------------------------------------
% Sampling theorem: fs must be at least twice the highest frequency we want
% to keep. At 16 kHz we can represent everything up to 8 kHz, enough for
% speech and music classification.
cfg.fs           = 16000;                  % sampling frequency (Hz)
cfg.clip_len     = 3.0;                    % clip length (s)
cfg.clip_samples = round(cfg.clip_len * cfg.fs);   % 48000 samples (fixed)
cfg.mono         = true;                   % average channels down to mono
cfg.max_zero_pad_fraction = 0.25;          % never pad more than 25% with zeros

%% Framing and FFT --------------------------------------------------------
% Short frames let us assume the signal is roughly stationary inside one
% frame; the Hamming window reduces spectral leakage before the FFT.
cfg.frame_ms  = 25;                        % frame length (ms)
cfg.hop_ms    = 10;                        % hop between frames (ms)
cfg.frame_len = round(cfg.frame_ms / 1000 * cfg.fs);   % 400 samples
cfg.hop_len   = round(cfg.hop_ms   / 1000 * cfg.fs);   % 160 samples
cfg.window    = 'hamming';                 % window applied to each frame
cfg.nfft      = 512;                       % FFT size (zero-padded frame)
cfg.eps       = eps;                       % added before log to avoid log(0)
cfg.zcr_threshold = 1e-11;                 % ignore sign flips at numerical zero

% Number of frames in one standard clip: 1 + floor((48000-400)/160) = 298.
cfg.n_frames = 1 + floor((cfg.clip_samples - cfg.frame_len) / cfg.hop_len);

%% Mel filterbank and MFCC ------------------------------------------------
% The mel scale mimics how the ear hears pitch: fine resolution at low
% frequencies, coarser at high frequencies.
cfg.n_mels     = 40;                       % triangular mel filters
cfg.n_mfcc     = 13;                       % cepstral coefficients c1..c13
cfg.mel_k      = 2595;                     % mel formula constant
cfg.mel_f_sp   = 700;                      % mel formula frequency constant
cfg.mel_f_min  = 0;                        % lowest mel filter edge (Hz)
cfg.mel_f_max  = cfg.fs / 2;               % highest mel filter edge (Hz)
cfg.mfcc_drop_c0 = true;                   % drop c0, keep c1..c13

% Delta features use a regression window of +/- 2 frames.
cfg.delta_window = 2;

%% Band-pass filter -------------------------------------------------------
% Removes DC/rumble below 80 Hz and hiss above 7 kHz before feature
% extraction. Butterworth order 4, applied zero-phase as a forward-backward
% sosfilt with reflection padding (see apply_bandpass.m).
cfg.use_filter = true;                     % master switch for the band-pass
cfg.bp_order   = 4;                        % Butterworth order
cfg.bp_low_hz  = 80;                       % lower passband edge (Hz)
cfg.bp_high_hz = 7000;                     % upper passband edge (Hz)

%% Pitch (autocorrelation, primary method) --------------------------------
% A 40 ms frame contains several periods of a 60-500 Hz voice. Voicing is
% decided from the normalized autocorrelation peak and the frame RMS.
cfg.pitch_frame_ms = 40;
cfg.pitch_hop_ms   = 10;
cfg.pitch_frame_len = round(cfg.pitch_frame_ms / 1000 * cfg.fs);  % 640
cfg.pitch_hop_len   = round(cfg.pitch_hop_ms   / 1000 * cfg.fs);  % 160
cfg.f0_min_hz = 60;                        % lowest searched pitch (Hz)
cfg.f0_max_hz = 500;                       % highest searched pitch (Hz)
cfg.voicing_acf_threshold = 0.30;          % normalized ACF peak >= this
cfg.voicing_rms_threshold = 0.01;          % frame RMS must be above this
cfg.pitch_octave_ratio   = 0.90;           % take half-lag if this close to peak
cfg.pitch_tone_bw_hz     = 30;             % bandwidth used by the above-range guard (Hz)
cfg.pitch_tone_energy_fraction = 0.50;     % pure-tone test: fraction of energy near one line

%% Feature vector and classes --------------------------------------------
cfg.N_FEATURES = 63;                       % fixed length, see DECISIONS.md
cfg.model_version = 1;                     % stored in models/classifier.mat
cfg.classes    = {'speech', 'music', 'noise'};   % fixed order everywhere

% Human-readable names in the same fixed order as the 63 features. Used in
% features.mat and in the report tables.
cfg.feature_names = [ ...
    arrayfun(@(k) sprintf('mfcc_mean_%d',  k), 1:cfg.n_mfcc, 'UniformOutput', false), ...
    arrayfun(@(k) sprintf('mfcc_std_%d',   k), 1:cfg.n_mfcc, 'UniformOutput', false), ...
    arrayfun(@(k) sprintf('dmfcc_mean_%d', k), 1:cfg.n_mfcc, 'UniformOutput', false), ...
    arrayfun(@(k) sprintf('dmfcc_std_%d',  k), 1:cfg.n_mfcc, 'UniformOutput', false), ...
    {'zcr_mean', 'zcr_std', ...
     'rms_mean', 'rms_std', ...
     'log_energy_mean', 'log_energy_std', ...
     'centroid_mean_hz', 'centroid_std_hz', ...
     'f0_mean_hz', 'f0_std_hz', 'voiced_ratio'}];

assert(numel(cfg.feature_names) == cfg.N_FEATURES, ...
    'config: feature_names must list exactly N_FEATURES entries');

%% Reproducibility --------------------------------------------------------
cfg.seed = 42;                             % rng(cfg.seed) in every script

%% Augmentation (training data only) --------------------------------------
% One augmented copy per training clip. Validation and test stay clean.
cfg.use_augment          = true;
cfg.aug_copies           = 1;              % extra copies per training clip
cfg.aug_gain_db          = 6;              % random gain in +/-6 dB
cfg.aug_shift_s          = 0.5;            % circular shift in +/-0.5 s
cfg.aug_pitch_semitones  = 2;              % pitch shift in +/-2 semitones

% Phase-vocoder settings used when pitch_shift must keep the clip length.
cfg.pitch_stretch_window_ms = 40;          % analysis window (ms)
cfg.pitch_stretch_overlap   = 0.75;        % 75% overlap between frames

%% Dataset and split rules ------------------------------------------------
% At most 900 clips per class, balanced. Tiny mode is the quick smoke test.
cfg.n_per_class       = 900;
cfg.tiny              = false;
cfg.tiny_n_per_class  = 20;

% Noise uses UrbanSound8K folds. Music uses a seeded file-level split so all
% segments of a track stay together. Speech uses a seeded speaker-level split
% so all utterances of one speaker stay together (no speaker leakage).
cfg.split_ratios      = [0.70, 0.15, 0.15];   % train / validation / test
cfg.split_names       = {'train', 'val', 'test'};
cfg.noise_train_folds = 1:7;
cfg.noise_val_folds   = 8:9;
cfg.noise_test_folds  = 10;
cfg.concat_max_attempts = 100;             % safety limit when joining short clips

% UrbanSound8K classes that are not treated as noise: they contain music or
% speech-like sounds.
cfg.urbansound_exclude = {'street_music', 'children_playing'};

%% Noise robustness -------------------------------------------------------
cfg.snr_db_list  = [20, 10, 5, 0, -5];                  % target SNR (dB)
cfg.noise_models = {'gaussian', 'rayleigh', 'nakagami'}; % test conditions
cfg.nakagami_m   = [0.5, 1, 2];                          % Nakagami m values

%% Model settings ---------------------------------------------------------
% Baseline is a multiclass SVM; the main model is a two-layer MLP.
cfg.svm_kernel     = 'rbf';
cfg.mlp_layers     = [64, 32];
cfg.accuracy_gate  = 0.75;                 % hard gate on clean test accuracy
cfg.accuracy_target = 0.85;                % target to aim for
cfg.mlp_epochs      = 1000;                % training epochs for the MLP
cfg.lssvm_lambda    = 1e-3;                % ridge term of the kernel least-squares SVM

%% Paths ------------------------------------------------------------------
% Actual layout in data/raw, verified on 2026-12-11 (DECISIONS.md section 3).
% Change these paths here if a dataset is moved or named differently.
cfg.data_dir      = fullfile(cfg.root, 'data');
cfg.raw_dir       = fullfile(cfg.data_dir, 'raw');
cfg.processed_dir = fullfile(cfg.data_dir, 'processed');

% The Kaggle zip unpacks UrbanSound8K folds directly into the dataset
% folder (there is no audio/ subfolder) and keeps the CSV at that same level.
cfg.urbansound_dir          = fullfile(cfg.raw_dir, 'Urban8KSounds');
cfg.urbansound_audio_dir    = cfg.urbansound_dir;   % fold1..fold10 live here
cfg.urbansound_metadata_csv = fullfile(cfg.urbansound_dir, 'UrbanSound8K.csv');

cfg.gtzan_dir       = fullfile(cfg.raw_dir, 'GTZAN');
cfg.gtzan_audio_dir = fullfile(cfg.gtzan_dir, 'genres_original');

% Speech class uses LibriSpeech dev-clean: <speaker>/<chapter>/*.flac.
cfg.librispeech_dir = fullfile(cfg.raw_dir, 'LibriSpeech');
cfg.speech_dir      = fullfile(cfg.librispeech_dir, 'dev-clean');

% Generated files and result folders.
cfg.processed_clips_dir = fullfile(cfg.processed_dir, 'clips');
cfg.labels_csv    = fullfile(cfg.data_dir, 'labels.csv');
cfg.features_mat  = fullfile(cfg.data_dir, 'features.mat');
cfg.models_dir    = fullfile(cfg.root, 'models');
cfg.model_file    = fullfile(cfg.models_dir, 'classifier.mat');
cfg.results_dir   = fullfile(cfg.root, 'results');
cfg.figures_dir   = fullfile(cfg.results_dir, 'figures');
cfg.tables_dir    = fullfile(cfg.results_dir, 'tables');
cfg.demo_samples_dir = fullfile(cfg.root, 'demo', 'samples');
cfg.golden_features_mat = fullfile(cfg.root, 'tests', 'golden', 'golden_features.mat');
cfg.clean_metrics_csv   = fullfile(cfg.tables_dir, 'clean_metrics.csv');
cfg.noise_robustness_csv = fullfile(cfg.tables_dir, 'noise_robustness.csv');

% Optional extensions (new files only; the Sprint 3 results stay unchanged).
% 1) Clean test accuracy with the band-pass OFF, added next to the noise table.
cfg.noise_robustness_clean_csv = fullfile(cfg.tables_dir, 'noise_robustness_with_clean.csv');
% 2) MLP trained with one noisy copy per training row. A labelled extra, not
%    the pipeline default: noise normally appears only in the robustness tests.
cfg.model_mlp_noiseaug_file = fullfile(cfg.models_dir, 'model_mlp_noiseaug.mat');
cfg.noise_aug_snr_min = -5;                % random training SNR range (dB)
cfg.noise_aug_snr_max = 20;
% 3) Noise-augmented robustness table and the two-model comparison figure.
cfg.noise_robustness_noiseaug_csv = fullfile(cfg.tables_dir, 'noise_robustness_noiseaug.csv');
cfg.noiseaug_figure = fullfile(cfg.figures_dir, 'accuracy_vs_snr_noiseaug.png');

% Tiny smoke-test override. scripts/run_all.m sets this environment variable
% so s01..s05 write under tiny/ and never touch the real labels, features,
% models or results. Raw data paths are unchanged.
tiny_root = getenv('AUDIO_TINY_ROOT');
if ~isempty(tiny_root)
    cfg.data_dir      = fullfile(tiny_root, 'data');
    cfg.processed_dir = fullfile(cfg.data_dir, 'processed');
    cfg.processed_clips_dir = fullfile(cfg.processed_dir, 'clips');
    cfg.labels_csv    = fullfile(cfg.data_dir, 'labels.csv');
    cfg.features_mat  = fullfile(cfg.data_dir, 'features.mat');
    cfg.models_dir    = fullfile(tiny_root, 'models');
    cfg.model_file    = fullfile(cfg.models_dir, 'classifier.mat');
    cfg.results_dir   = fullfile(tiny_root, 'results');
    cfg.figures_dir   = fullfile(cfg.results_dir, 'figures');
    cfg.tables_dir    = fullfile(cfg.results_dir, 'tables');
    cfg.clean_metrics_csv = fullfile(cfg.tables_dir, 'clean_metrics.csv');
    cfg.noise_robustness_csv = fullfile(cfg.tables_dir, 'noise_robustness.csv');
end

end
