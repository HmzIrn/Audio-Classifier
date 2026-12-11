function tests = test_config
%TEST_CONFIG  Check that config.m contains the decisions from DECISIONS.md.
tests = functiontests(localfunctions);
end

function testRequiredFields(testCase)
cfg = config();
required = {'fs', 'clip_len', 'clip_samples', 'frame_len', 'hop_len', ...
    'nfft', 'n_mels', 'n_mfcc', 'bp_low_hz', 'bp_high_hz', 'bp_order', ...
    'seed', 'snr_db_list', 'noise_models', 'nakagami_m', 'n_per_class', ...
    'classes', 'N_FEATURES', 'use_filter', 'use_augment', 'tiny', ...
    'raw_dir', 'urbansound_dir', 'gtzan_dir', 'speech_dir', ...
    'split_ratios', 'split_names', 'labels_csv', 'features_mat'};
for k = 1:numel(required)
    verifyTrue(testCase, isfield(cfg, required{k}), ...
        sprintf('Missing config field: %s', required{k}));
end
end

function testCoreValues(testCase)
cfg = config();
verifyEqual(testCase, cfg.fs, 16000);
verifyEqual(testCase, cfg.clip_len * cfg.fs, 48000);
verifyEqual(testCase, cfg.N_FEATURES, 63);
verifyEqual(testCase, cfg.classes, {'speech', 'music', 'noise'});
verifyEqual(testCase, cfg.frame_len, 400);
verifyEqual(testCase, cfg.hop_len, 160);
verifyEqual(testCase, cfg.nfft, 512);
verifyEqual(testCase, cfg.n_mels, 40);
verifyEqual(testCase, cfg.n_mfcc, 13);
verifyEqual(testCase, cfg.seed, 42);
verifyEqual(testCase, cfg.bp_low_hz, 80);
verifyEqual(testCase, cfg.bp_high_hz, 7000);
verifyEqual(testCase, cfg.bp_order, 4);
end
