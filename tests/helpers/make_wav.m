function filepath = make_wav(x, fs, bits_per_sample)
%MAKE_WAV  Write a signal to a temporary .wav file for the unit tests.
%
%   filepath = make_wav(x, fs)
%   filepath = make_wav(x, fs, bits_per_sample)
%
%   x may be mono (one column) or multi-channel (one column per channel), so
%   tests can create stereo files at any sample rate. The file is written to
%   the system temp folder and the caller deletes it with delete(filepath)
%   when the test is done.

if nargin < 3 || isempty(bits_per_sample)
    bits_per_sample = 16;
end

% tempname returns a unique path; the .wav extension lets audiowrite pick
% the WAV format automatically.
filepath = [tempname, '.wav'];
audiowrite(filepath, x, fs, 'BitsPerSample', bits_per_sample);

end
