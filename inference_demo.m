%% Audio classification: inference (speech / music / noise)
% Classifies audio clips with the trained MLP, step by step.
% Put this file in the project root (the folder with config.m), set MATLAB's
% current folder to that root, and press RUN (whole script, from the top).


clc;
clear all;
delete(findall(0, 'Type', 'figure'));   % kill every old figure, even hidden ones
close all force;
set(0, 'DefaultFigurePosition', [100 100 1000 560]);   % big figures, so saved PNGs are readable

%% 1. Setup
fprintf('\n===== 1. Setup =====\n');
if ~isfile('config.m') && isfolder('Audio-Classifier-main')
    cd('Audio-Classifier-main');       % started one level above the project
end
assert(isfile('config.m'), ...
    'Set the current folder to the project root (the folder that contains config.m).');
addpath(pwd); addpath(genpath('src')); addpath(genpath('scripts')); addpath(genpath('tests')); addpath('demo');
cfg = config();
fprintf('fs = %d Hz, clip = %.1f s, %d features\n', cfg.fs, cfg.clip_len, cfg.N_FEATURES);
% remember figures that exist before this run (normally none)
bf = findall(0, 'Type', 'figure');
baseNums = [];
if ~isempty(bf), baseNums = [bf.Number]; end

%% 2. Load the trained model
fprintf('\n===== 2. Load the trained model =====\n');
model = load(cfg.model_file);          % models/classifier.mat (the MLP)
fprintf('Model type: %s\n', model.model_type);
fprintf('Classes: %s\n', strjoin(model.classes, ', '));

%% 3. Choose an audio file
fprintf('\n===== 3. Choose an audio file =====\n');
audioPath = fullfile(cfg.demo_samples_dir, 'speech_test_1.wav');   % default demo clip
mine = dir(fullfile('mytests', '**', '*.mp3'));        % use your own file if there is one
if isempty(mine), mine = dir(fullfile('mytests', '**', '*.wav')); end
if ~isempty(mine)
    audioPath = fullfile(mine(1).folder, mine(1).name);
end
% To pick your own file, uncomment these lines:
% [f, p] = uigetfile({'*.wav;*.flac;*.mp3;*.m4a;*.ogg', 'Audio files'});
% if isequal(f, 0), error('No file selected.'); end
% audioPath = fullfile(p, f);
disp(audioPath)

%% 4. Load and standardize (load_audio)
fprintf('\n===== 4. Load and standardize (load_audio) =====\n');
% mono, 16 kHz, exactly 3 s, zero mean, peak = 1
[x, fs] = load_audio(audioPath, cfg);
t = (0:numel(x)-1) / fs;
figure; plot(t, x); grid on
xlabel('Time (s)'); ylabel('Amplitude'); title('Loaded clip');
playSound = false;                     % true = play the clip (can time out in MATLAB Online)
if playSound, soundsc(x, fs); end

%% 5. Spectrum before and after the band-pass filter (for plotting only)
fprintf('\n===== 5. Spectrum before and after the band-pass filter (for plotting only) =====\n');
% extract_features applies the filter itself, so do not pass xf to it.
xf = apply_bandpass(x, cfg);
N = numel(x);
f = (0:N-1)' * fs / N;
w = hamming(N);
X0 = abs(fft(x  .* w));
X1 = abs(fft(xf .* w));
ref = max(X0);
figure
plot(f(1:N/2), 20*log10(X0(1:N/2)/ref + eps)); hold on
plot(f(1:N/2), 20*log10(X1(1:N/2)/ref + eps)); hold off
grid on; ylim([-120 5]); xlabel('Frequency (Hz)'); ylabel('dB');
legend('original', 'band-pass 80-7000 Hz'); title('Spectrum');

%% 6. Extract the 63 features (extract_features)
fprintf('\n===== 6. Extract the 63 features (extract_features) =====\n');
feat = extract_features(x, cfg);       % 1 x 63
disp(size(feat))
featTable = table(cfg.feature_names(:), feat(:), 'VariableNames', {'feature', 'value'});
disp(head(featTable, 10))

% What the network actually sees: features standardized with training mean/std
z = (feat - model.mu) ./ model.sigma;
figure; bar(z); grid on
xlabel('Feature index (1-13 MFCC mean ... 61-63 pitch)'); ylabel('z-score');
title('Standardized feature vector');

%% 7. Predict (predict_features)
fprintf('\n===== 7. Predict (predict_features) =====\n');
[labels, conf] = predict_features(feat, model, cfg);
label = labels{1};
conf = conf(1);
fprintf('%s -> %s (confidence %.2f)\n', 'This clip', label, conf);

%% 8. Same result in one call
fprintf('\n===== 8. Same result in one call =====\n');
[label2, conf2] = predict_clip(x, model, cfg);       % features + prediction
[label3, conf3] = classify_audio(audioPath);         % file path in, label out
assert(strcmp(label, label2) && strcmp(label, label3), 'Results differ!');
disp('All three routes agree.')

%% 9. Classify all demo samples
fprintf('\n===== 9. Classify all demo samples =====\n');
files = dir(fullfile(cfg.demo_samples_dir, '*.wav'));
n = numel(files);
name = strings(n, 1); expected = strings(n, 1);
predicted = strings(n, 1); confidence = zeros(n, 1);
for k = 1:n
    p = fullfile(files(k).folder, files(k).name);
    [lk, ck] = predict_clip(load_audio(p, cfg), model, cfg);
    name(k) = string(files(k).name);
    expected(k) = string(extractBefore(files(k).name, '_'));   % from file name
    predicted(k) = string(lk);
    confidence(k) = ck;
end
correct = predicted == expected;
results = table(name, expected, predicted, confidence, correct);
disp(results)
fprintf('Correct: %d of %d\n', sum(correct), n);

%% 10. Add noise and watch the prediction change
fprintf('\n===== 10. Add noise and watch the prediction change =====\n');
% Uses a speech clip and a music clip from demo/samples, so the result does not
% depend on the file chosen in section 3. The clean model is weak at low SNR
% (it tends to say "noise"). SNR = signal-to-noise ratio in dB (lower = noisier).
rng(cfg.seed);
noiseTests = {'speech_test_1.wav', 'music_test_1.wav'};
for q = 1:numel(noiseTests)
    xq = load_audio(fullfile(cfg.demo_samples_dir, noiseTests{q}), cfg);
    fprintf('\n%s (true class: %s)\n', noiseTests{q}, extractBefore(noiseTests{q}, '_'));
    for snr = [20 10 5 0 -5]
        y = add_noise(xq, snr, 'rayleigh', 1, cfg);   % try 'gaussian' or 'nakagami'
        [l, c] = predict_clip(y, model, cfg);
        fprintf('  SNR %3d dB -> %-6s (%.2f)\n', snr, l, c);
    end
end

%% 11. Record your own clip (optional, needs a microphone)
fprintf('\n===== 11. Record your own clip (optional, needs a microphone) =====\n');
recordNow = false;                     % set to true to record 3 s
if recordNow
    rec = audiorecorder(cfg.fs, 16, 1);
    disp('Recording...'); recordblocking(rec, cfg.clip_len); disp('Done.');
    myPath = fullfile(tempdir, 'my_clip.wav');
    audiowrite(myPath, getaudiodata(rec), cfg.fs);
    classify_audio(myPath);
end

%% 12. Clean model vs noise-augmented model
fprintf('\n===== 12. Clean model vs noise-augmented model =====\n');
% models/model_mlp_noiseaug.mat was trained with extra noisy copies of the
% training clips. Both models get the SAME noisy clip, so the comparison is fair.
% Only 10 demo clips are used here, so treat it as an example. The full
% numbers are in results/tables/noise_robustness*.csv.
% Needs sections 1 and 2 to have been run (cfg and model).
if ~isfile(cfg.model_mlp_noiseaug_file)
    error('Missing %s', cfg.model_mlp_noiseaug_file);
end
L = load(cfg.model_mlp_noiseaug_file);
modelNA = L.model;
files = dir(fullfile(cfg.demo_samples_dir, '*.wav'));
n = numel(files);
expected = strings(n, 1);
for k = 1:n
    expected(k) = string(extractBefore(files(k).name, '_'));   % class from file name
end
snrList = [20 10 5 0 -5];
accClean = zeros(size(snrList));
accNA = zeros(size(snrList));
rng(cfg.seed);
for i = 1:numel(snrList)
    okClean = 0; okNA = 0;
    for k = 1:n
        xk = load_audio(fullfile(files(k).folder, files(k).name), cfg);
        y = add_noise(xk, snrList(i), 'rayleigh', 1, cfg);
        fk = extract_features(y, cfg);
        lc = predict_features(fk, model, cfg);
        ln = predict_features(fk, modelNA, cfg);
        okClean = okClean + strcmp(lc{1}, expected(k));
        okNA = okNA + strcmp(ln{1}, expected(k));
    end
    accClean(i) = okClean / n;
    accNA(i) = okNA / n;
end
comparison = table(snrList(:), accClean(:), accNA(:), ...
    'VariableNames', {'snr_db', 'clean_model', 'noise_aug_model'});
disp(comparison)
figure
plot(snrList, accClean, '-o', snrList, accNA, '-s'); grid on
set(gca, 'XDir', 'reverse'); ylim([0 1.05]);
xlabel('SNR (dB)'); ylabel('Accuracy on the demo clips');
legend('clean model', 'noise-augmented model', 'Location', 'southwest');
title('Rayleigh noise: clean vs noise-augmented model');

%% 13. Verify the project
fprintf('\n===== 13. Verify the project =====\n');
% Checks that the key files exist, the saved models load, and the clean test
% accuracy reproduces the numbers in the report (MLP 0.9778, SVM 0.9630).
% This only needs data/features.mat and the saved models, not the raw datasets.
ok = true;
required = {cfg.model_file, cfg.features_mat, cfg.labels_csv, ...
    cfg.clean_metrics_csv, cfg.noise_robustness_csv, ...
    cfg.model_mlp_noiseaug_file, ...
    fullfile(cfg.models_dir, 'model_mlp.mat'), ...
    fullfile(cfg.models_dir, 'model_svm.mat')};
for k = 1:numel(required)
    found = isfile(required{k});
    ok = ok && found;
    tag = 'MISSING'; if found, tag = 'OK'; end
    fprintf('%-8s %s\n', tag, required{k});
end

% classifier.mat must be the neural network the brief asks for
fprintf('classifier.mat model type: %s\n', model.model_type);
ok = ok && startsWith(model.model_type, 'mlp');

% clean test accuracy from the stored test-split features
S = load(cfg.features_mat);
isTest = strcmp(S.split, 'test') & S.aug == 0;
ytest = cellstr(S.y(isTest));
fprintf('Test clips: %d\n', numel(ytest));
names = {'mlp', 'svm'};
expectedAcc = [0.9778, 0.9630];
for k = 1:2
    L = load(fullfile(cfg.models_dir, ['model_' names{k} '.mat']));
    pred = predict_features(S.X(isTest, :), L.model, cfg);
    acc = mean(strcmp(pred, ytest));
    match = abs(acc - expectedAcc(k)) < 0.005;
    ok = ok && match;
    tag = 'MISMATCH'; if match, tag = 'OK'; end
    fprintf('%s clean test accuracy: %.4f (report: %.4f) -> %s\n', ...
        upper(names{k}), acc, expectedAcc(k), tag);
end

if ok
    disp('PROJECT VERIFIED: files present, models load, accuracy matches the report.');
else
    disp('VERIFICATION FAILED: see the MISSING / MISMATCH lines above.');
end

%% 14. Classify every audio file in mytests (or the demo clips)
fprintf('\n===== 14. Classify every audio file in mytests (or the demo clips) =====\n');
% Put any .mp3 / .wav / .flac / .ogg / .m4a file in mytests (or a folder inside
% it), then run this section. No code changes are needed.
% True class is taken from the "known" list below, or from the folder name
% (put files in mytests/speech, mytests/music, mytests/noise), or from the start
% of the file name (speech_..., music_..., noise_...). Otherwise the verdict is "-".
if ~exist('cfg', 'var')
    addpath(pwd); addpath(genpath('src')); addpath(genpath('scripts')); addpath(genpath('tests')); addpath('demo');
    cfg = config();
end
if ~exist('model', 'var')
    model = load(cfg.model_file);
end
if ~isfolder('mytests') && isfile('sound_test.zip')
    unzip('sound_test.zip', 'mytests');
end
known = {'Continuous Heavy Rain.mp3',  'noise'; ...
         'Goodnight Star.mp3',         'music'; ...
         'How Sound Signals Work.mp3', 'speech'};

% Which files get the graphs of sections 14 to 23?
%   'mytests' = your own files, 'demo' = the 10 demo clips, 'both' = all of them
source = 'mytests';
switch source
    case 'mytests', srcDirs = {'mytests'};
    case 'demo',    srcDirs = {cfg.demo_samples_dir};
    case 'both',    srcDirs = {'mytests', cfg.demo_samples_dir};
    otherwise,      error('source must be ''mytests'', ''demo'' or ''both''.');
end
exts = {'*.mp3', '*.wav', '*.flac', '*.ogg', '*.m4a'};
found = [];
for d = 1:numel(srcDirs)
    for e = 1:numel(exts)
        found = [found; dir(fullfile(srcDirs{d}, '**', exts{e}))]; %#ok<AGROW>
    end
end
m = numel(found);
if m == 0
    error('No audio files found in: %s', strjoin(srcDirs, ', '));
end
fileName = strings(m, 1); expectedMy = strings(m, 1);
predictedMy = strings(m, 1); confMy = zeros(m, 1); verdict = strings(m, 1);
waves = cell(m, 1); titles = cell(m, 1);
for k = 1:m
    p = fullfile(found(k).folder, found(k).name);
    xk = load_audio(p, cfg);           % first 3 s, mono, 16 kHz
    [lk, ck] = predict_clip(xk, model, cfg);
    fileName(k) = string(found(k).name);
    predictedMy(k) = string(lk);
    confMy(k) = ck;
    % true class: 1) the "known" list, 2) the name of the folder the file is in
    % (speech / music / noise), 3) the start of the file name (speech_..., music_...)
    expectedMy(k) = "?";
    row = find(strcmpi(known(:, 1), found(k).name), 1);
    if ~isempty(row)
        expectedMy(k) = string(known{row, 2});
    else
        [~, parentName] = fileparts(found(k).folder);
        for c = ["speech", "music", "noise"]
            if lower(string(parentName)) == c || startsWith(lower(string(found(k).name)), c)
                expectedMy(k) = c;
                break
            end
        end
    end
    if expectedMy(k) == "?"
        verdict(k) = "-";
    elseif expectedMy(k) == predictedMy(k)
        verdict(k) = "correct";
    else
        verdict(k) = "wrong";
    end
    % keep what is needed for the stacked waveform figure below
    Nn = numel(xk);
    waves{k} = xk;
    titles{k} = sprintf('%s -> %s (%.2f)', found(k).name, lk, ck);
end

% Waveforms of all files, one under the other
tt = (0:Nn-1) / cfg.fs;
figure('Name', 'Waveforms');
for k = 1:m
    subplot(m, 1, k); plot(tt, waves{k}); grid on
    title(titles{k}, 'Interpreter', 'none'); ylabel('Amplitude');
end
xlabel('Time (s)');

myResults = table(fileName, expectedMy, predictedMy, confMy, verdict);
disp(myResults)
fprintf('%d files classified. Known files correct: %d of %d\n', m, ...
    sum(verdict == "correct"), sum(verdict ~= "-"));

%% 15. Noise test on your own files (mytests)
fprintf('\n===== 15. Noise test on your own files (mytests) =====\n');
% Same idea as sections 10 and 12, but for the files in mytests.
% Needs sections 1, 2 and 14 to have been run first.
% The accuracy curve uses only files whose true class is known (see section 14).
if ~exist('expectedMy', 'var') || ~exist('found', 'var')
    error('Run section 14 first (it finds the files and their classes).');
end
if ~exist('modelNA', 'var')
    L = load(cfg.model_mlp_noiseaug_file);
    modelNA = L.model;
end
snrMy = [20 10 5 0 -5];
hasLabel = expectedMy ~= "?";
predC = strings(m, numel(snrMy)); confC = zeros(m, numel(snrMy));
predN = strings(m, numel(snrMy)); confN = zeros(m, numel(snrMy));
noisy10 = cell(m, 1); noisy0 = cell(m, 1);
rng(cfg.seed);
for k = 1:m
    xk = waves{k};                     % clip stored by section 14
    for i = 1:numel(snrMy)
        y = add_noise(xk, snrMy(i), 'rayleigh', 1, cfg);
        fk = extract_features(y, cfg);
        [lc, cc] = predict_features(fk, model, cfg);
        [ln, cn] = predict_features(fk, modelNA, cfg);
        predC(k, i) = string(lc{1}); confC(k, i) = cc(1);
        predN(k, i) = string(ln{1}); confN(k, i) = cn(1);
        if snrMy(i) == 10, noisy10{k} = y; end
        if snrMy(i) == 0,  noisy0{k} = y; end
    end
end

% All predictions in one table (variable perFile)
[kk, ii] = ndgrid(1:m, 1:numel(snrMy));
perFile = table(fileName(kk(:)), expectedMy(kk(:)), reshape(snrMy(ii(:)), [], 1), ...
    predC(:), confC(:), predN(:), confN(:), 'VariableNames', ...
    {'file', 'true_class', 'snr_db', 'clean_pred', 'clean_conf', 'noiseaug_pred', 'noiseaug_conf'});
disp(perFile)

% Accuracy vs SNR over your labelled files (same layout as the demo-clip curve)
if any(hasLabel)
    accC = zeros(1, numel(snrMy)); accN = zeros(1, numel(snrMy));
    for i = 1:numel(snrMy)
        accC(i) = mean(predC(hasLabel, i) == expectedMy(hasLabel));
        accN(i) = mean(predN(hasLabel, i) == expectedMy(hasLabel));
    end
    comparisonMy = table(snrMy(:), accC(:), accN(:), ...
        'VariableNames', {'snr_db', 'clean_model', 'noise_aug_model'});
    disp(comparisonMy)
    figure
    plot(snrMy, accC, '-o', snrMy, accN, '-s'); grid on
    set(gca, 'XDir', 'reverse'); ylim([0 1.05]);
    xlabel('SNR (dB)'); ylabel('Accuracy on your files');
    legend('clean model', 'noise-augmented model', 'Location', 'southwest');
    title(sprintf('Rayleigh noise on your files (%d labelled files)', nnz(hasLabel)));
else
    warning('No file has a known class, so no accuracy curve. See section 14 for how to label files.');
end

% Clean vs noisy waveforms (first 6 files), prediction of the clean model in each title
show = min(m, 6);
tt15 = (0:numel(waves{1})-1) / cfg.fs;
figure('Name', 'Your files: clean vs noisy');
for k = 1:show
    subplot(show, 3, 3*(k-1) + 1); plot(tt15, waves{k}); grid on
    title(sprintf('clean -> %s', predictedMy(k))); ylabel(found(k).name, 'Interpreter', 'none');
    subplot(show, 3, 3*(k-1) + 2); plot(tt15, noisy10{k}); grid on
    title(sprintf('10 dB -> %s', predC(k, 2)));
    subplot(show, 3, 3*(k-1) + 3); plot(tt15, noisy0{k}); grid on
    title(sprintf('0 dB -> %s', predC(k, 4)));
end

%% 16. Filters: low-pass, high-pass and band-pass
fprintf('\n===== 16. Filters: low-pass, high-pass and band-pass =====\n');
try
    assert(exist('waves', 'var') == 1, 'Run sections 1, 2 and 14 first.');
    flt = design_filters(cfg);
    [Hbp, wf] = freqz(flt.sos, 4096, cfg.fs); Hbp = flt.g * Hbp;
    Hlp = flt.g_low  * freqz(flt.sos_low,  4096, cfg.fs);
    Hhp = flt.g_high * freqz(flt.sos_high, 4096, cfg.fs);
    figure('Name', 'Filters');
    subplot(2, 1, 1);
    plot(wf, 20*log10(abs(Hlp) + eps)); hold on
    plot(wf, 20*log10(abs(Hhp) + eps)); plot(wf, 20*log10(abs(Hbp) + eps)); hold off
    ylim([-80 5]); grid on; xlabel('Frequency (Hz)'); ylabel('Magnitude (dB)');
    legend(sprintf('low-pass %d Hz', cfg.bp_high_hz), sprintf('high-pass %d Hz', cfg.bp_low_hz), ...
        sprintf('band-pass %d-%d Hz', cfg.bp_low_hz, cfg.bp_high_hz), 'Location', 'south');
    title(sprintf('Butterworth filters, order %d: frequency response', cfg.bp_order));
    x1 = waves{1}(:); N1 = numel(x1); w1 = hamming(N1); f1 = (0:N1/2-1)' * cfg.fs / N1;
    ref0 = max(abs(fft(x1 .* w1)));
    spec = @(y) 20*log10(abs(fft(y .* w1)) / ref0 + eps);
    S0 = spec(x1);
    % zero-phase filtering with padding (same method as apply_bandpass; filtfilt is unstable here)
    pad = min(cfg.fs, N1);
    xp = [flipud(x1(1:pad)); x1; flipud(x1(end-pad+1:end))];
    ylp = sosfilt(flt.sos_low, xp) * flt.g_low;
    ylp = flipud(sosfilt(flt.sos_low, flipud(ylp))) * flt.g_low; ylp = ylp(pad+1:pad+N1);
    yhp = sosfilt(flt.sos_high, xp) * flt.g_high;
    yhp = flipud(sosfilt(flt.sos_high, flipud(yhp))) * flt.g_high; yhp = yhp(pad+1:pad+N1);
    S1 = spec(ylp);
    S2 = spec(yhp);
    S3 = spec(apply_bandpass(x1, cfg));          % same filter the classifier uses
    subplot(2, 1, 2);
    plot(f1, S0(1:N1/2), 'Color', [0.6 0.6 0.6]); hold on
    plot(f1, S1(1:N1/2)); plot(f1, S2(1:N1/2)); plot(f1, S3(1:N1/2), 'LineWidth', 1.2); hold off
    grid on; xlabel('Frequency (Hz)'); ylabel('dB'); ylim([-150 10]);
    legend('original', 'low-pass', 'high-pass', 'band-pass');
    title(['Filters applied to ' char(fileName(1))], 'Interpreter', 'none');
catch err
    warning('Section 16 skipped: %s', err.message);
end

%% 17. Zero-crossing rate, RMS, energy and spectral centroid
fprintf('\n===== 17. ZCR, RMS, energy and spectral centroid =====\n');
try
    assert(exist('waves', 'var') == 1, 'Run sections 1, 2 and 14 first.');
    flds = {'zcr', 'rms', 'log_energy', 'centroid'};
    ttl = {'Zero-crossing rate', 'RMS', 'Log energy', 'Spectral centroid (Hz)'};
    meanVals = zeros(m, 4);
    figure('Name', 'ZCR RMS energy centroid');
    for k = 1:m
        ff = frame_features(apply_bandpass(waves{k}, cfg), cfg);
        tf = (0:numel(ff.zcr)-1)' * cfg.hop_len / cfg.fs;
        for q = 1:4
            subplot(4, 1, q); hold on
            plot(tf, ff.(flds{q}));
            meanVals(k, q) = mean(ff.(flds{q}));
        end
    end
    for q = 1:4
        subplot(4, 1, q); hold off; grid on; ylabel(ttl{q});
    end
    xlabel('Time (s)');
    subplot(4, 1, 1); legend(cellstr(fileName), 'Interpreter', 'none', 'Location', 'best');
    timeFeat = table(fileName, meanVals(:, 1), meanVals(:, 2), meanVals(:, 3), meanVals(:, 4), ...
        'VariableNames', {'file', 'mean_zcr', 'mean_rms', 'mean_log_energy', 'mean_centroid_hz'});
    disp(timeFeat)
catch err
    warning('Section 17 skipped: %s', err.message);
end

%% 18. MFCC
fprintf('\n===== 18. MFCC =====\n');
try
    assert(exist('waves', 'var') == 1, 'Run sections 1, 2 and 14 first.');
    figure('Name', 'MFCC');
    for k = 1:m
        C = mfcc_custom(apply_bandpass(waves{k}, cfg), cfg);
        subplot(m, 1, k);
        imagesc((0:size(C, 1)-1) * cfg.hop_len / cfg.fs, 1:size(C, 2), C.'); axis xy; colorbar
        title(titles{k}, 'Interpreter', 'none'); ylabel('MFCC');
    end
    xlabel('Time (s)');
catch err
    warning('Section 18 skipped: %s', err.message);
end

%% 19. Spectrograms
fprintf('\n===== 19. Spectrograms =====\n');
try
    assert(exist('waves', 'var') == 1, 'Run sections 1, 2 and 14 first.');
    figure('Name', 'Spectrograms');
    for k = 1:m
        subplot(m, 1, k);
        spectrogram(waves{k}, hamming(400), 240, 512, cfg.fs, 'yaxis');
        title(titles{k}, 'Interpreter', 'none');
    end
catch err
    warning('Section 19 skipped: %s', err.message);
end

%% 20. Pitch detection: autocorrelation vs cepstrum
fprintf('\n===== 20. Pitch detection: autocorrelation vs cepstrum =====\n');
try
    assert(exist('waves', 'var') == 1, 'Run sections 1, 2 and 14 first.');
    voicedRatio = zeros(m, 2); medPitch = zeros(m, 2);
    figure('Name', 'Pitch tracks');
    for k = 1:m
        [fa, va] = pitch_autocorr(waves{k}, cfg);
        [fc, vc] = pitch_cepstrum(waves{k}, cfg);
        fa = fa(:); fc = fc(:); va = logical(va(:)); vc = logical(vc(:));
        tp = (0:numel(fa)-1)' * cfg.pitch_hop_len / cfg.fs;
        subplot(m, 1, k);
        plot(tp(va), fa(va), '.'); hold on; plot(tp(vc), fc(vc), 'o'); hold off
        ylim([0 520]); grid on; ylabel('f0 (Hz)');
        title(titles{k}, 'Interpreter', 'none');
        if k == 1, legend('autocorrelation', 'cepstrum'); end
        voicedRatio(k, :) = [mean(va) mean(vc)];
        medPitch(k, :) = [median(fa(va)) median(fc(vc))];
    end
    xlabel('Time (s)');
    pitchTable = table(fileName, voicedRatio(:, 1), voicedRatio(:, 2), medPitch(:, 1), medPitch(:, 2), ...
        'VariableNames', {'file', 'voiced_ac', 'voiced_cep', 'median_f0_ac', 'median_f0_cep'});
    disp(pitchTable)
    disp('Rain and music are not voiced, so empty or sparse pitch tracks are expected.')

    % accuracy on synthetic tones (known pitch), clean and with Gaussian noise
    tones = [100 150 220 300 440]; snrsP = [Inf 10 0];
    tP = (0:cfg.clip_samples-1)' / cfg.fs;
    errAC = zeros(numel(tones), numel(snrsP)); errCE = errAC;
    rng(cfg.seed);
    for a = 1:numel(tones)
        clean = sin(2*pi*tones(a)*tP);
        for b = 1:numel(snrsP)
            if isinf(snrsP(b)), xt = clean; else, xt = add_noise(clean, snrsP(b), 'gaussian', 1, cfg); end
            xt = xt / max(abs(xt));
            [f1p, v1] = pitch_autocorr(xt, cfg); [f2p, v2] = pitch_cepstrum(xt, cfg);
            errAC(a, b) = abs(median(f1p(logical(v1))) - tones(a)) / tones(a) * 100;
            errCE(a, b) = abs(median(f2p(logical(v2))) - tones(a)) / tones(a) * 100;
        end
    end
    pitchErr = table(tones(:), errAC(:, 1), errAC(:, 2), errAC(:, 3), errCE(:, 1), errCE(:, 2), errCE(:, 3), ...
        'VariableNames', {'tone_hz', 'ac_clean', 'ac_10dB', 'ac_0dB', 'cep_clean', 'cep_10dB', 'cep_0dB'});
    disp(pitchErr)
    figure('Name', 'Pitch error');
    bar([mean(errAC, 1, 'omitnan'); mean(errCE, 1, 'omitnan')]');
    set(gca, 'XTickLabel', {'clean', '10 dB', '0 dB'}); grid on
    ylabel('Mean pitch error (%)'); legend('autocorrelation', 'cepstrum');
    title('Pitch detection error on synthetic tones (100-440 Hz)');
catch err
    warning('Section 20 skipped: %s', err.message);
end

%% 21. Pitch shifting
fprintf('\n===== 21. Pitch shifting =====\n');
try
    assert(exist('waves', 'var') == 1, 'Run sections 1, 2 and 14 first.');
    tS = (0:cfg.clip_samples-1)' / cfg.fs;
    tone = sin(2*pi*300*tS);
    shifted = pitch_shift(tone, 7, cfg);
    NS = numel(tone); wS = hamming(NS); fS = (0:NS/2-1)' * cfg.fs / NS;
    A = abs(fft(tone .* wS)); B = abs(fft(shifted .* wS));
    [~, ia] = max(A(1:NS/2)); [~, ib] = max(B(1:NS/2));
    fprintf('300 Hz tone shifted by +7 semitones: peak %.0f Hz -> %.0f Hz (expected %.0f Hz)\n', ...
        fS(ia), fS(ib), 300 * 2^(7/12));
    figure('Name', 'Pitch shifting');
    plot(fS, 20*log10(A(1:NS/2) / max(A) + eps)); hold on
    plot(fS, 20*log10(B(1:NS/2) / max(B) + eps)); hold off
    xlim([0 1000]); grid on; xlabel('Frequency (Hz)'); ylabel('dB');
    legend('original 300 Hz', '+7 semitones'); title('Pitch shifting with a phase vocoder');
    % does the classifier still recognise your files after a pitch shift?
    shifts = [-4 4];
    shiftPred = strings(m, numel(shifts));
    for k = 1:m
        for s = 1:numel(shifts)
            lab = predict_clip(pitch_shift(waves{k}, shifts(s), cfg), model, cfg);
            shiftPred(k, s) = string(lab);
        end
    end
    shiftTable = table(fileName, expectedMy, predictedMy, shiftPred(:, 1), shiftPred(:, 2), ...
        'VariableNames', {'file', 'true_class', 'original', 'minus4_semitones', 'plus4_semitones'});
    disp(shiftTable)
catch err
    warning('Section 21 skipped: %s', err.message);
end

%% 22. Noise models: Gaussian, Rayleigh and Nakagami-m
fprintf('\n===== 22. Noise models: Gaussian, Rayleigh and Nakagami-m =====\n');
try
    % (a) results on the full test set (405 clips), band-pass on
    R = readtable(cfg.noise_robustness_csv);
    R = R(R.use_filter == 1, :);
    lbl = strings(height(R), 1);
    for r = 1:height(R)
        if string(R.model(r)) == "nakagami"
            lbl(r) = "nakagami m=" + string(R.m(r));
        else
            lbl(r) = string(R.model(r));
        end
    end
    figure('Name', 'Noise models, full test set'); hold on
    uq = unique(lbl, 'stable');
    for q = 1:numel(uq)
        mk = lbl == uq(q);
        [sv, od] = sort(R.snr_db(mk), 'descend'); av = R.accuracy(mk);
        plot(sv, av(od), '-o');
    end
    hold off; grid on; set(gca, 'XDir', 'reverse'); ylim([0 1.05]);
    xlabel('SNR (dB)'); ylabel('Accuracy (full test set)'); legend(cellstr(uq), 'Location', 'southwest');
    title('Clean model under different noise models (results/tables)');

    % (b) the same noise models on the demo clips, clean vs noise-trained model
    dfs = dir(fullfile(cfg.demo_samples_dir, '*.wav')); nd = numel(dfs);
    dclips = cell(nd, 1); dtrue = strings(nd, 1);
    for k = 1:nd
        dclips{k} = load_audio(fullfile(dfs(k).folder, dfs(k).name), cfg);
        dtrue(k) = string(extractBefore(dfs(k).name, '_'));
    end
    if ~exist('modelNA', 'var')
        LL = load(cfg.model_mlp_noiseaug_file); modelNA = LL.model;
    end
    conds = {'gaussian', 1; 'rayleigh', 1; 'nakagami', 0.5; 'nakagami', 1; 'nakagami', 2};
    snrsN = [10 0];
    nR = size(conds, 1) * numel(snrsN);
    condName = strings(nR, 1); snrCol = zeros(nR, 1); accCl = zeros(nR, 1); accNa = zeros(nR, 1);
    rng(cfg.seed); r = 0;
    for c = 1:size(conds, 1)
        for s = 1:numel(snrsN)
            r = r + 1; okC = 0; okN = 0;
            for k = 1:nd
                y = add_noise(dclips{k}, snrsN(s), conds{c, 1}, conds{c, 2}, cfg);
                fk = extract_features(y, cfg);
                lc = predict_features(fk, model, cfg);
                ln = predict_features(fk, modelNA, cfg);
                okC = okC + (string(lc{1}) == dtrue(k));
                okN = okN + (string(ln{1}) == dtrue(k));
            end
            condName(r) = string(conds{c, 1});
            if strcmp(conds{c, 1}, 'nakagami'), condName(r) = "nakagami m=" + string(conds{c, 2}); end
            snrCol(r) = snrsN(s); accCl(r) = okC / nd; accNa(r) = okN / nd;
        end
    end
    noiseModels = table(condName, snrCol, accCl, accNa, ...
        'VariableNames', {'noise', 'snr_db', 'clean_model', 'noise_aug_model'});
    disp(noiseModels)
catch err
    warning('Section 22 skipped: %s', err.message);
end

%% 23. Confusion matrix and metrics (demo clips + your labelled files)
fprintf('\n===== 23. Confusion matrix and metrics =====\n');
try
    assert(exist('expectedMy', 'var') == 1, 'Run sections 1, 2 and 14 first.');
    dfs = dir(fullfile(cfg.demo_samples_dir, '*.wav'));
    yT = strings(0, 1); yP = strings(0, 1);
    for k = 1:numel(dfs)
        lab = predict_clip(load_audio(fullfile(dfs(k).folder, dfs(k).name), cfg), model, cfg);
        yT(end+1, 1) = string(extractBefore(dfs(k).name, '_')); %#ok<AGROW>
        yP(end+1, 1) = string(lab); %#ok<AGROW>
    end
    hl = expectedMy ~= "?";
    yT = [yT; expectedMy(hl)]; yP = [yP; predictedMy(hl)];
    mt = metrics(cellstr(yT), cellstr(yP), cfg.classes);
    fprintf('Files used: %d, accuracy: %.3f\n', numel(yT), mt.accuracy);
    disp(table(cfg.classes(:), mt.precision, mt.recall, mt.f1, ...
        'VariableNames', {'class', 'precision', 'recall', 'f1'}))
    figure('Name', 'Confusion matrix');
    imagesc(mt.confusion); colormap(flipud(gray)); colorbar; axis square
    set(gca, 'XTick', 1:3, 'XTickLabel', cfg.classes, 'YTick', 1:3, 'YTickLabel', cfg.classes);
    xlabel('Predicted class'); ylabel('True class');
    title('Confusion matrix: demo clips + your files');
    for a = 1:3
        for b = 1:3
            tc = 'k'; if mt.confusion(a, b) > max(mt.confusion(:))/2, tc = 'w'; end
            text(b, a, sprintf('%d', mt.confusion(a, b)), 'HorizontalAlignment', 'center', 'FontSize', 14, 'Color', tc);
        end
    end
catch err
    warning('Section 23 skipped: %s', err.message);
end
