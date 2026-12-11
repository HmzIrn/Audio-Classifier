function tests = test_load_audio
%TEST_LOAD_AUDIO  Unit tests for src/load_audio.m.
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testStereoResampleAndLength(testCase)
cfg = testCase.TestData.cfg;
[x, fs_in] = make_tone(440, 1.2, 44100);
stereo = [x, 0.5 * x];
p = make_wav(stereo, fs_in);
cleanup = onCleanup(@() delete(p));

[y, fs] = load_audio(p, cfg);
verifySize(testCase, y, [cfg.clip_samples, 1]);
verifyEqual(testCase, fs, cfg.fs);
verifyTrue(testCase, all(isfinite(y)));
end

function testPeakAndMean(testCase)
cfg = testCase.TestData.cfg;
[x, fs_in] = make_tone(440, 1.0);
p = make_wav(x, fs_in);
cleanup = onCleanup(@() delete(p));

y = load_audio(p, cfg);
verifyLessThanOrEqual(testCase, max(abs(y)), 1 + 1e-12);
verifyLessThan(testCase, abs(mean(y)), 1e-3);
end

function testSilentFile(testCase)
cfg = testCase.TestData.cfg;
p = make_wav(zeros(16000, 1), 16000);
cleanup = onCleanup(@() delete(p));

y = load_audio(p, cfg);
verifyEqual(testCase, y, zeros(cfg.clip_samples, 1));
verifyFalse(testCase, any(isnan(y)) || any(isinf(y)));
end

function testLongToneIsTrimmed(testCase)
cfg = testCase.TestData.cfg;
[x, fs_in] = make_tone(440, 5.0);
p = make_wav(x, fs_in);
cleanup = onCleanup(@() delete(p));

[y, fs] = load_audio(p, cfg);
verifySize(testCase, y, [cfg.clip_samples, 1]);
verifyEqual(testCase, fs, cfg.fs);

% The dominant FFT bin must still be the 440 Hz tone.
Y = abs(fft(y));
f = (0:numel(y) - 1)' * fs / numel(y);
[~, k] = max(Y(2:end));
f_peak = f(k + 1);
verifyEqual(testCase, f_peak, 440, 'AbsTol', 5);
end

function testMissingFileGivesReadableError(testCase)
cfg = testCase.TestData.cfg;
missing = fullfile(tempdir, 'this_file_does_not_exist_12345.wav');
verifyError(testCase, @() load_audio(missing, cfg), ...
    'load_audio:fileNotFound');
end
