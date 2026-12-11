function [x, fs] = load_audio(path, cfg)
%LOAD_AUDIO  Read one audio file and turn it into a standard clip.
%
%   [x, fs] = load_audio(path, cfg)
%
%   Pipeline (DECISIONS.md section 2):
%     read -> mono (average channels) -> resample to cfg.fs
%          -> fix length to cfg.clip_samples -> subtract mean -> peak normalize
%
%   x is a column vector of exactly cfg.clip_samples samples. A silent clip
%   stays all zeros; it never becomes NaN. Short files are zero-padded here.
%   The dataset builder instead joins short source clips before writing them,
%   so this padding path is mainly used when one short file is loaded directly
%   (for example in the demo or the report figures).

if ~isfile(path)
    error('load_audio:fileNotFound', 'Audio file not found: %s', path);
end

try
    [x, fs] = audioread(path);
catch err
    error('load_audio:readFailed', 'Could not read audio file %s: %s', ...
        path, err.message);
end

% Average channels so every clip is mono.
if size(x, 2) > 1
    x = mean(x, 2);
end
x = double(x(:));

% Sampling theorem: resample changes the sampling rate without changing the
% sound (the spectrum is mapped onto the new frequency axis).
if fs ~= cfg.fs
    x = resample(x, cfg.fs, fs);
    fs = cfg.fs;
end

% Fix the length. Longer clips keep their first 3 s; shorter clips are
% zero-padded (the dataset builder joins short clips before this point).
n = numel(x);
if n > cfg.clip_samples
    x = x(1:cfg.clip_samples);
elseif n < cfg.clip_samples
    x = [x; zeros(cfg.clip_samples - n, 1)];
end

% Remove DC and normalize the peak to 1. A silent clip stays zeros.
x = x - mean(x);
peak = max(abs(x));
if peak > 0
    x = x / peak;
end

end
