function tests = test_extract_features
%TEST_EXTRACT_FEATURES  Unit tests for src/extract_features.m.
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testShapeAndFiniteness(testCase)
cfg = testCase.TestData.cfg;
signals = {make_tone(440, 3.0), randn(cfg.clip_samples, 1), zeros(cfg.clip_samples, 1)};
for k = 1:numel(signals)
    f = extract_features(signals{k}, cfg);
    verifySize(testCase, f, [1, cfg.N_FEATURES]);
    verifyTrue(testCase, all(isfinite(f)));
end
end

function testDeterministic(testCase)
cfg = testCase.TestData.cfg;
x = make_fixed_clip(cfg);
f1 = extract_features(x, cfg);
f2 = extract_features(x, cfg);
verifyEqual(testCase, f1, f2);
end

function testAmplitudeInvariance(testCase)
cfg = testCase.TestData.cfg;
x = make_fixed_clip(cfg);
f1 = extract_features(x, cfg);
f2 = extract_features(0.3 * x, cfg);
verifyEqual(testCase, f1, f2, 'AbsTol', 1e-6);
end

function testFilterFlagChangesHumFeatures(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);
[hum, ~] = make_tone(20, 3.0);
x_hum = x + 0.1 * hum;

cfg_off = cfg;
cfg_off.use_filter = false;
f_off = extract_features(x_hum, cfg_off);
f_on = extract_features(x_hum, cfg);
verifyGreaterThan(testCase, norm(f_on - f_off) / max(norm(f_off), eps), 0.01);

% With the filter on, adding the 20 Hz hum must barely change the features.
f_clean = extract_features(x, cfg);
relative_change = norm(f_on - f_clean) / max(norm(f_clean), eps);
verifyLessThan(testCase, relative_change, 0.05);
end

function testPitchEntriesAreFinite(testCase)
% Sprint 2 replaced the zero placeholder with real pitch statistics (see the
% DECISIONS.md Change log). The 440 Hz clip must now report a pitch near 440.
cfg = testCase.TestData.cfg;
f = extract_features(make_fixed_clip(cfg), cfg);
verifyTrue(testCase, all(isfinite(f(61:63))));
verifyGreaterThan(testCase, f(61), 0);
verifyGreaterThan(testCase, f(63), 0.5);
end

function testGoldenVector(testCase)
cfg = testCase.TestData.cfg;
verifyTrue(testCase, isfile(cfg.golden_features_mat), ...
    'Golden file missing: run the golden-generation step once.');
loaded = load(cfg.golden_features_mat);
f = extract_features(make_fixed_clip(cfg), cfg);
verifyEqual(testCase, f, loaded.f, 'AbsTol', 1e-9);
end
