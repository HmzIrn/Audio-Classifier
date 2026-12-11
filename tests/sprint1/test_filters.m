function tests = test_filters
%TEST_FILTERS  Unit tests for design_filters.m and apply_bandpass.m.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
testCase.TestData.cfg = cfg;
testCase.TestData.f = design_filters(cfg);
end

function testMagnitudeResponse(testCase)
cfg = testCase.TestData.cfg;
f = testCase.TestData.f;

[H, w] = freqz(f.sos, 8192, cfg.fs);
mag_db = 20 * log10(abs(f.g * H) + cfg.eps);

at_20  = interp1(w, mag_db, 20);
at_100 = interp1(w, mag_db, 100);
at_1k  = interp1(w, mag_db, 1000);

% 20 Hz is deep in the stopband; 100 Hz and 1 kHz are in the passband.
verifyLessThanOrEqual(testCase, at_20, at_1k - 30);
verifyEqual(testCase, at_100, at_1k, 'AbsTol', 1);
end

function testSinePassesAndHumIsRemoved(testCase)
cfg = testCase.TestData.cfg;
x = make_tone(1000, 2.0);
y = apply_bandpass(x, cfg);
ratio = sqrt(mean(y .^ 2) / mean(x .^ 2));
verifyGreaterThanOrEqual(testCase, ratio, 0.98);
verifyLessThanOrEqual(testCase, ratio, 1.02);

[hum, ~] = make_tone(20, 2.0);
y_hum = apply_bandpass(hum, cfg);
hum_ratio = sqrt(mean(y_hum .^ 2) / mean(hum .^ 2));
verifyLessThan(testCase, hum_ratio, 0.05);
end

function testStabilityAndImpulse(testCase)
cfg = testCase.TestData.cfg;
f = testCase.TestData.f;

[~, poles, ~] = sos2zp(f.sos, f.g);
verifyTrue(testCase, all(abs(poles) < 1), 'Filter poles must be inside the unit circle');

impulse = zeros(cfg.clip_samples, 1);
impulse(1) = 1;
y = apply_bandpass(impulse, cfg);
verifyTrue(testCase, all(isfinite(y)));
verifyEqual(testCase, numel(y), cfg.clip_samples);
end

function testLengthPreserved(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);
y = apply_bandpass(x, cfg);
verifyEqual(testCase, size(y), size(x));
end
