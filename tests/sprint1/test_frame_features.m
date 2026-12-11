function tests = test_frame_features
%TEST_FRAME_FEATURES  Unit tests for src/frame_features.m.
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testSineFeatures(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);
feat = frame_features(x, cfg);

expected_zcr = 2 * 440 / cfg.fs;
verifyEqual(testCase, mean(feat.zcr), expected_zcr, 'AbsTol', 0.005);
verifyEqual(testCase, mean(feat.rms), 1 / sqrt(2), 'AbsTol', 0.01);
verifyEqual(testCase, mean(feat.centroid), 440, 'AbsTol', 30);
end

function testWhiteNoiseFeatures(testCase)
cfg = testCase.TestData.cfg;
rng(cfg.seed);
x = randn(cfg.clip_samples, 1);
x = x / max(abs(x));
feat = frame_features(x, cfg);

verifyGreaterThanOrEqual(testCase, mean(feat.zcr), 0.45);
verifyLessThanOrEqual(testCase, mean(feat.zcr), 0.55);
verifyEqual(testCase, mean(feat.centroid), cfg.fs / 4, 'AbsTol', 400);
end

function testSilenceIsFinite(testCase)
cfg = testCase.TestData.cfg;
feat = frame_features(zeros(cfg.clip_samples, 1), cfg);

verifyEqual(testCase, feat.zcr, zeros(cfg.n_frames, 1));
verifyEqual(testCase, feat.rms, zeros(cfg.n_frames, 1));
verifyFalse(testCase, any(isnan([feat.zcr; feat.rms; feat.log_energy; feat.centroid])));
verifyFalse(testCase, any(isinf([feat.zcr; feat.rms; feat.log_energy; feat.centroid])));
end
