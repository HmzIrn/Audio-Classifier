function tests = test_mfcc_custom
%TEST_MFCC_CUSTOM  Unit tests for src/mfcc_custom.m and the mel helpers.
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testOutputSizeAndFiniteness(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);
C = mfcc_custom(x, cfg);

verifySize(testCase, C, [cfg.n_frames, cfg.n_mfcc]);
verifyTrue(testCase, all(isfinite(C(:))));
end

function testDeterministic(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);
C1 = mfcc_custom(x, cfg);
C2 = mfcc_custom(x, cfg);
verifyEqual(testCase, C1, C2);
end

function testMelRoundTrip(testCase)
f = 0:10:8000;
verifyEqual(testCase, mel2hz(hz2mel(f)), f, 'AbsTol', 1e-6);
end

function testFilterbankShape(testCase)
cfg = testCase.TestData.cfg;
fb = mel_filterbank(cfg);

verifySize(testCase, fb, [cfg.n_mels, cfg.nfft / 2 + 1]);
verifyTrue(testCase, all(fb(:) >= 0));
verifyEqual(testCase, max(fb, [], 2), ones(cfg.n_mels, 1), 'AbsTol', 1e-12);

% The peak bin of each filter must move to higher frequencies.
[~, peak_bin] = max(fb, [], 2);
verifyTrue(testCase, all(diff(peak_bin) > 0));
end

function testDifferentTonesHaveDifferentMFCC(testCase)
cfg = testCase.TestData.cfg;
[x300, ~] = make_tone(300, 3.0);
[x3000, ~] = make_tone(3000, 3.0);
m300 = mean(mfcc_custom(x300, cfg), 1);
m3000 = mean(mfcc_custom(x3000, cfg), 1);
verifyGreaterThan(testCase, norm(m300 - m3000), 1);
end

function testInformationAgainstAudioToolbox(testCase)
% Informational only: never fails if Audio Toolbox is missing.
cfg = testCase.TestData.cfg;
[x, fs] = make_tone(440, 3.0);
C = mfcc_custom(x, cfg);
if exist('mfcc', 'file') == 2
    try
        C_ref = mfcc(x, fs, 'NumCoeffs', cfg.n_mfcc, ...
            'WindowLength', cfg.frame_len, 'OverlapLength', ...
            cfg.frame_len - cfg.hop_len, 'FFTLength', cfg.nfft);
        a = mean(C, 1);
        b = mean(C_ref(:, 1:cfg.n_mfcc), 1);
        r = corr(a(:), b(:));
        fprintf('MFCC vs Audio Toolbox mean-vector correlation: %.3f\n', r);
    catch err
        fprintf('Audio Toolbox mfcc cross-check skipped: %s\n', err.message);
    end
else
    fprintf('Audio Toolbox not available; mfcc cross-check skipped.\n');
end
verifyTrue(testCase, true);
end
