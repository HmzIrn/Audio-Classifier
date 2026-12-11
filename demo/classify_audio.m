function [label, conf] = classify_audio(filepath)
%CLASSIFY_AUDIO  Demo wrapper: file path in, label and confidence out.
%
%   [label, conf] = classify_audio(filepath)
%
%   Reads one audio file (any sample rate, mono or stereo), runs the same
%   pipeline as training, and prints a one-line result:
%
%       speech_test_1.wav -> speech (confidence 0.98)
%
%   This function only calls the shared steps, so its answer is identical to
%   the batch pipeline:
%     load_audio      read, mono, resample, fix length, normalize
%     extract_features features (filter included when cfg.use_filter)
%     predict_clip    standardize and score with the saved model
%
%   A missing or empty file gives a clear error instead of a deep stack.

cfg = config();

if nargin < 1 || isempty(filepath) || ...
        ~(ischar(filepath) || isstring(filepath))
    error('classify_audio:noFile', ...
        'Give one audio file path, for example classify_audio(''demo/samples/speech_test_1.wav'').');
end
filepath = char(filepath);

if ~isfile(filepath)
    error('classify_audio:fileNotFound', 'Audio file not found: %s', filepath);
end
d = dir(filepath);
if d.bytes == 0
    error('classify_audio:emptyFile', 'Audio file is empty (0 bytes): %s', filepath);
end
if ~isfile(cfg.model_file)
    error('classify_audio:noModel', ...
        'models/classifier.mat missing: run scripts/s03_train.m first.');
end

try
    x = load_audio(filepath, cfg);
catch err
    error('classify_audio:readFailed', ...
        'Could not read audio file %s: %s', filepath, err.message);
end

model = load(cfg.model_file);
[label, conf] = predict_clip(x, model, cfg);

[~, name, ext] = fileparts(filepath);
fprintf('%s -> %s (confidence %.2f)\n', [name ext], label, conf);
end
