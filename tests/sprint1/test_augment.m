function tests = test_augment
%TEST_AUGMENT  Unit tests for src/augment.m and src/pitch_shift.m.
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testGain(testCase)
cfg = testCase.TestData.cfg;
rng(cfg.seed);
x = randn(cfg.clip_samples, 1);
x = x / max(abs(x));

requested_db = 3;
y = augment(x, cfg, requested_db, 0, 0);
measured_db = 20 * log10(sqrt(mean(y .^ 2) / mean(x .^ 2)));
verifyEqual(testCase, measured_db, requested_db, 'AbsTol', 0.1);
end

function testCircularShift(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);

y = augment(x, cfg, 0, 0.1, 0);
verifyEqual(testCase, numel(y), numel(x));
verifyEqual(testCase, sort(abs(y)), sort(abs(x)), 'AbsTol', 1e-12);
end

function testPitchUpOctave(testCase)
cfg = testCase.TestData.cfg;
[x, fs] = make_tone(440, 3.0);
y = augment(x, cfg, 0, 0, 12);

verifyEqual(testCase, numel(y), cfg.clip_samples);
f_peak = dominant_frequency(y, fs);
verifyEqual(testCase, f_peak, 880, 'RelTol', 0.05);
end

function testPitchDownOctave(testCase)
cfg = testCase.TestData.cfg;
[x, fs] = make_tone(440, 3.0);
y = augment(x, cfg, 0, 0, -12);

verifyEqual(testCase, numel(y), cfg.clip_samples);
f_peak = dominant_frequency(y, fs);
verifyEqual(testCase, f_peak, 220, 'RelTol', 0.05);
end

function testFixedSeedIsRepeatable(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);

rng(cfg.seed);
y1 = augment(x, cfg);
rng(cfg.seed);
y2 = augment(x, cfg);
verifyEqual(testCase, y1, y2);
end

function f = dominant_frequency(x, fs)
Y = abs(fft(x));
n = numel(x);
f_axis = (0:n - 1)' * fs / n;
[~, k] = max(Y(2:floor(n / 2)));
f = f_axis(k + 1);
end
