function tests = test_pitch
%TEST_PITCH  Unit tests for src/pitch_autocorr.m and src/pitch_cepstrum.m.
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testPureSines(testCase)
cfg = testCase.TestData.cfg;
methods = {@pitch_autocorr, @pitch_cepstrum};
for freq = [100, 220, 440]
    [x, ~] = make_tone(freq, 3.0);
    for m = 1:numel(methods)
        [f0, voiced] = methods{m}(x, cfg);
        verifyGreaterThan(testCase, mean(voiced), 0.9, ...
            sprintf('%s: voiced ratio too low at %d Hz', func2str(methods{m}), freq));
        median_f0 = median(f0(voiced));
        verifyLessThanOrEqual(testCase, abs(median_f0 - freq) / freq, 0.02, ...
            sprintf('%s: f0 %.2f Hz at %d Hz', func2str(methods{m}), median_f0, freq));
    end
end
end

function testHarmonicComplex(testCase)
cfg = testCase.TestData.cfg;
t = (0:cfg.clip_samples - 1)' / cfg.fs;
x = zeros(size(t));
for h = 1:5
    x = x + sin(2 * pi * 150 * h * t);
end
x = x / max(abs(x));

methods = {@pitch_autocorr, @pitch_cepstrum};
for m = 1:numel(methods)
    [f0, voiced] = methods{m}(x, cfg);
    median_f0 = median(f0(voiced));
    verifyEqual(testCase, median_f0, 150, 'AbsTol', 3, ...
        sprintf('%s: octave error on harmonic complex', func2str(methods{m})));
end
end

function testWhiteNoiseIsUnvoiced(testCase)
cfg = testCase.TestData.cfg;
rng(cfg.seed);
x = randn(cfg.clip_samples, 1);
x = x / max(abs(x));

methods = {@pitch_autocorr, @pitch_cepstrum};
for m = 1:numel(methods)
    [~, voiced] = methods{m}(x, cfg);
    verifyLessThan(testCase, mean(voiced), 0.2);
end
end

function testSilenceIsUnvoicedAndFinite(testCase)
cfg = testCase.TestData.cfg;
x = zeros(cfg.clip_samples, 1);
methods = {@pitch_autocorr, @pitch_cepstrum};
for m = 1:numel(methods)
    [f0, voiced] = methods{m}(x, cfg);
    verifyFalse(testCase, any(voiced));
    verifyEqual(testCase, f0, zeros(size(f0)));
    verifyTrue(testCase, all(isfinite(f0)));
end
end

function testNoisyTone(testCase)
cfg = testCase.TestData.cfg;
rng(cfg.seed);
t = (0:cfg.clip_samples - 1)' / cfg.fs;
x = sin(2 * pi * 200 * t);
n = randn(cfg.clip_samples, 1);
snr_db = 10;
n = n * sqrt(mean(x .^ 2) / (mean(n .^ 2) * 10 ^ (snr_db / 10)));
x = x + n;
x = x / max(abs(x));

methods = {@pitch_autocorr, @pitch_cepstrum};
for m = 1:numel(methods)
    [f0, voiced] = methods{m}(x, cfg);
    verifyGreaterThan(testCase, mean(voiced), 0.5);
    median_f0 = median(f0(voiced));
    verifyLessThanOrEqual(testCase, abs(median_f0 - 200) / 200, 0.05);
end
end

function testOutOfRangeToneIsNotVoiced(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(600, 3.0);
methods = {@pitch_autocorr, @pitch_cepstrum};
for m = 1:numel(methods)
    [f0, voiced] = methods{m}(x, cfg);
    verifyLessThan(testCase, mean(voiced), 0.3);
    verifyTrue(testCase, all(isfinite(f0)));
end
end
