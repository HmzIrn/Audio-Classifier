function tests = test_pitch_shift
%TEST_PITCH_SHIFT  Unit tests for src/pitch_shift.m (phase vocoder).
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testLengthPreserved(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(300, 3.0);
y = pitch_shift(x, 7, cfg);
verifyEqual(testCase, numel(y), cfg.clip_samples);
verifyTrue(testCase, all(isfinite(y)));
end

function testPlusSevenSemitones(testCase)
cfg = testCase.TestData.cfg;
[x, fs] = make_tone(300, 3.0);
y = pitch_shift(x, 7, cfg);
expected = 300 * 2 ^ (7 / 12);
verifyEqual(testCase, dominant_frequency(y, fs), expected, 'RelTol', 0.03);
end

function testRoundTrip(testCase)
cfg = testCase.TestData.cfg;
[x, fs] = make_tone(300, 3.0);
y = pitch_shift(x, 5, cfg);
z = pitch_shift(y, -5, cfg);
verifyEqual(testCase, numel(z), cfg.clip_samples);
verifyEqual(testCase, dominant_frequency(z, fs), 300, 'RelTol', 0.03);
end

function f = dominant_frequency(x, fs)
Y = abs(fft(x));
n = numel(x);
f_axis = (0:n - 1)' * fs / n;
[~, k] = max(Y(2:floor(n / 2)));
f = f_axis(k + 1);
end
