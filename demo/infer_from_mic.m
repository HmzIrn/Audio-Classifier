function [label, conf, x] = infer_from_mic(seconds, model_path)
%INFER_FROM_MIC  Record a clip from the microphone and classify it.
%
%   [label, conf] = infer_from_mic()
%   [label, conf] = infer_from_mic(seconds)
%   [label, conf] = infer_from_mic(seconds, model_path)
%   [label, conf, x] = infer_from_mic(...)
%
%   Records cfg.clip_len seconds (default 3.0 s) at cfg.fs (16 kHz), mono,
%   16-bit with audiorecorder, then runs the same steps as classify_audio:
%     fix length -> subtract mean -> peak normalize
%     -> extract_features -> predict_clip
%
%   By default this uses models/model_mlp_noiseaug.mat (the noise-augmented
%   MLP), not models/classifier.mat. Live microphone audio has a room noise
%   floor, and the clean classifier was shown to flip to "noise" with >0.98
%   confidence once the SNR drops to about 15 dB. The noise-augmented model
%   was trained on noisy copies and handles that case, at a small clean-test
%   cost (0.9654 vs 0.9778). Pass a model path as the second argument to
%   override, e.g. fullfile(config().models_dir, 'classifier.mat').
%
%   The raw capture is always saved to demo/mic_capture.wav so you can listen
%   to it and re-score it with classify_audio. Raw peak/RMS are printed before
%   normalization; a very low level means the wrong input device or a muted
%   microphone, not a model problem.
%
%   This uses the project pipeline (zero-phase band-pass, float64), NOT the
%   causal deployment pipeline that runs on the AZ3166, so the label can
%   occasionally differ from what the board shows.
%
%   label  one of cfg.classes (char): 'speech', 'music' or 'noise'
%   conf   largest posterior probability, clipped to [0, 1]
%   x      the normalized clip (cfg.clip_samples x 1, double)

cfg = config();

if nargin < 1 || isempty(seconds)
    seconds = cfg.clip_len;
end
if ~isnumeric(seconds) || ~isscalar(seconds) || ~isfinite(seconds) || seconds <= 0
    error('infer_from_mic:badDuration', ...
        'Recording length must be a positive number of seconds.');
end

if nargin < 2 || isempty(model_path)
    if isfile(cfg.model_mlp_noiseaug_file)
        model_path = cfg.model_mlp_noiseaug_file;
    else
        model_path = cfg.model_file;      % fallback: clean MLP
    end
else
    model_path = char(model_path);
    if ~isfile(model_path)
        candidate = fullfile(cfg.root, model_path);   % relative to project root
        if isfile(candidate)
            model_path = candidate;
        end
    end
end
if ~isfile(model_path)
    error('infer_from_mic:noModel', ...
        'Model file not found: %s', model_path);
end

% Mono 16-bit capture at the dataset sampling rate, so no resampling is needed.
rec = audiorecorder(cfg.fs, 16, 1);
fprintf('Recording %.1f s from the microphone ... speak now.\n', seconds);
recordblocking(rec, seconds);
x = double(getaudiodata(rec, 'double'));
if size(x, 2) > 1
    x = mean(x, 2);
end
x = x(:);

% Raw level diagnostics BEFORE peak normalization: if the capture is nearly
% silent, normalization would amplify the noise floor and the features are
% meaningless. getaudiodata(...,'double') is already in [-1, 1].
x = x - mean(x);
raw_peak = max(abs(x));
raw_rms = sqrt(mean(x .^ 2));
fprintf('  captured %d samples, raw peak %.4f, raw RMS %.4f\n', ...
    numel(x), raw_peak, raw_rms);
if raw_peak < 0.01
    warning('infer_from_mic:lowLevel', ...
        ['Microphone level is very low (peak %.4f). Check the MATLAB input ' ...
         'device (audiodevinfo), the OS microphone level, and speak closer.'], ...
        raw_peak);
end
if raw_peak >= 0.999
    warning('infer_from_mic:clipping', ...
        'Capture is clipping (peak %.4f). Lower the microphone gain.', raw_peak);
end

% Save the raw capture for listening / debugging with classify_audio.
capture_file = fullfile(cfg.root, 'demo', 'mic_capture.wav');
try
    audiowrite(capture_file, x, cfg.fs);
    fprintf('  raw capture saved to %s\n', capture_file);
catch err
    warning('infer_from_mic:saveFailed', ...
        'Could not save %s: %s', capture_file, err.message);
end

% Same clipping/padding and normalization as load_audio.m.
if numel(x) > cfg.clip_samples
    x = x(1:cfg.clip_samples);
elseif numel(x) < cfg.clip_samples
    x = [x; zeros(cfg.clip_samples - numel(x), 1)];
end
x = x - mean(x);
peak = max(abs(x));
if peak > 0
    x = x / peak;
else
    warning('infer_from_mic:silent', ...
        'The recording is completely silent; the prediction is meaningless.');
end

L = load(model_path);
if isfield(L, 'model')
    model = L.model;
else
    model = L;                            % classifier.mat stores fields at top level
end
fprintf('  model: %s\n', model_path);
[label, conf] = predict_clip(x, model, cfg);

% Show all class scores when available (patternnet output is a softmax).
if strcmp(model.model_type, 'mlp_patternnet')
    f = extract_features(x, cfg);
    Z = (f - model.mu) ./ model.sigma;
    P = double(model.mdl(Z.')).';
    fprintf('  scores:');
    for k = 1:numel(model.classes)
        fprintf(' %s %.3f', model.classes{k}, P(k));
    end
    fprintf('\n');
end

fprintf('microphone (%.1f s) -> %s (confidence %.2f)\n', seconds, label, conf);
end
