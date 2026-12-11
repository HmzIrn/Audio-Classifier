function tests = test_features_with_pitch
%TEST_FEATURES_WITH_PITCH  Checks the pitch block (entries 61-63).
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testTonePitch(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);
f = extract_features(x, cfg);
verifySize(testCase, f, [1, cfg.N_FEATURES]);
verifyTrue(testCase, all(isfinite(f)));
verifyLessThanOrEqual(testCase, abs(f(61) - 440) / 440, 0.02, ...
    sprintf('f0 mean is %.2f Hz, expected 440 Hz', f(61)));
verifyGreaterThan(testCase, f(63), 0.9);
end

function testNoiseHasLowVoicedRatio(testCase)
cfg = testCase.TestData.cfg;
rng(cfg.seed);
x = randn(cfg.clip_samples, 1);
f = extract_features(x, cfg);
verifyLessThan(testCase, f(63), 0.2);
verifyTrue(testCase, all(isfinite(f)));
end

function testSilenceGivesZeroPitch(testCase)
cfg = testCase.TestData.cfg;
f = extract_features(zeros(cfg.clip_samples, 1), cfg);
verifyEqual(testCase, f(61:63), [0, 0, 0]);
verifyTrue(testCase, all(isfinite(f)));
end

function testGoldenDiffersOnlyInPitchBlock(testCase)
% The Sprint 1 golden vector had zeros in entries 61-63. The new vector must
% keep entries 1-60 bit-identical, so the pitch work cannot change the rest.
cfg = testCase.TestData.cfg;
old_file = fullfile(cfg.root, 'tests', 'golden', 'golden_features_sprint1.mat');
verifyTrue(testCase, isfile(old_file), 'Sprint 1 golden vector is missing.');
old = load(old_file);
f = extract_features(make_fixed_clip(cfg), cfg);
verifyEqual(testCase, f(1:60), old.f_sprint1(1:60), 'AbsTol', 1e-9);
verifyGreaterThan(testCase, norm(f(61:63) - old.f_sprint1(61:63)), 0);
end
