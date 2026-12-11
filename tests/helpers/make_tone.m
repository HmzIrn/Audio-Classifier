function [x, fs] = make_tone(freq_hz, duration_s, fs, amplitude)
%MAKE_TONE  Generate a pure sine wave for the unit tests.
%
%   [x, fs] = make_tone(freq_hz)             % 1 s at cfg.fs, amplitude 1
%   [x, fs] = make_tone(freq_hz, duration_s) % chosen length at cfg.fs
%   [x, fs] = make_tone(freq_hz, duration_s, fs)
%   [x, fs] = make_tone(freq_hz, duration_s, fs, amplitude)
%
%   x is a column vector, the same shape that load_audio returns, so tests
%   can feed it straight into the pipeline. The default sampling rate comes
%   from config.m, which keeps the tests consistent with the project.

if nargin < 2 || isempty(duration_s)
    duration_s = 1.0;                      % convenient default for tests
end
if nargin < 3 || isempty(fs)
    cfg = config();
    fs = cfg.fs;
end
if nargin < 4 || isempty(amplitude)
    amplitude = 1.0;
end

n_samples = round(duration_s * fs);
t = (0:n_samples - 1)' / fs;               % time axis in seconds (column)
x = amplitude * sin(2 * pi * freq_hz * t);

end
