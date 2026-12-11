function tests = test_noise_models
%TEST_NOISE_MODELS  Noise generators and the exact-SNR mixing rule.
%
%   The Statistics and Machine Learning Toolbox is not installed, so this
%   test does not use kstest2 or gamrnd. The two-sample Kolmogorov-Smirnov
%   statistic is written by hand (largest gap between the two empirical CDFs).
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
rng(cfg.seed);
testCase.TestData.cfg = cfg;

% Two test signals: a pure tone and a speech-like harmonic stack with an
% amplitude envelope (so the signal power changes over time).
t = (0:cfg.clip_samples - 1)' / cfg.fs;
tone = sin(2 * pi * 440 * t);

speechlike = zeros(size(t));
for h = 1:5
    speechlike = speechlike + (1 / h) * sin(2 * pi * 150 * h * t);
end
speechlike = speechlike .* (0.6 + 0.4 * sin(2 * pi * 3 * t));

testCase.TestData.tone = tone;
testCase.TestData.speechlike = speechlike;
end

function testSnrIsExact(testCase)
%Every model, every m, every SNR, on both test signals.
cfg = testCase.TestData.cfg;
signals = {testCase.TestData.tone, testCase.TestData.speechlike};
conditions = conditions_list(cfg);

for s = 1:numel(signals)
    x = signals{s};
    ps = mean(x .^ 2);
    for c = 1:size(conditions, 1)
        for snr = cfg.snr_db_list
            y = add_noise(x, snr, conditions{c, 1}, conditions{c, 2}, cfg);
            pn = mean((y - x) .^ 2);
            measured = 10 * log10(ps / pn);
            verifyEqual(testCase, measured, snr, 'AbsTol', 0.1, ...
                sprintf('%s m=%g at %g dB', conditions{c, 1}, ...
                conditions{c, 2}, snr));
        end
    end
end
end

function testGeneratorsHaveUnitVariance(testCase)
%E[r^2] = 1 for every generator, so all models start from the same power.
cfg = testCase.TestData.cfg;
conditions = conditions_list(cfg);
n_samples = 100000;

for c = 1:size(conditions, 1)
    n = noise_models(n_samples, conditions{c, 1}, conditions{c, 2}, cfg);
    power = mean(n .^ 2);
    verifyEqual(testCase, power, 1, 'RelTol', 0.05, ...
        sprintf('%s m=%g is not unit variance', conditions{c, 1}, ...
        conditions{c, 2}));
end
end

function testNakagamiOneMatchesRayleigh(testCase)
%Nakagami with m = 1 is Rayleigh. Compare the two envelopes with a
%hand-written two-sample KS statistic.
cfg = testCase.TestData.cfg;
n = 100000;
r_ray = abs(noise_models(n, 'rayleigh', [], cfg));
r_nak = abs(noise_models(n, 'nakagami', 1, cfg));

D = ks_statistic(r_ray, r_nak);
critical = 1.95 * sqrt((n + n) / (n * n));   % 0.001 critical value
verifyLessThan(testCase, D, critical, ...
    sprintf('KS statistic %.4f is above the 0.001 critical value %.4f', ...
    D, critical));
end

function testNakagamiVarianceFollowsM(testCase)
%For Omega = 1, var(r^2) = 1/m. This separates the three m values.
cfg = testCase.TestData.cfg;
n = 100000;
m_list = cfg.nakagami_m;
for k = 1:numel(m_list)
    m = m_list(k);
    w = abs(noise_models(n, 'nakagami', m, cfg)) .^ 2;
    verifyEqual(testCase, var(w), 1 / m, 'RelTol', 0.10, ...
        sprintf('var(r^2) for m=%g', m));
end
end

function testSignsAreSymmetric(testCase)
%The random sign keeps the Rayleigh and Nakagami noise zero-mean.
cfg = testCase.TestData.cfg;
n_samples = 100000;
conditions = conditions_list(cfg);
for c = 1:size(conditions, 1)
    n = noise_models(n_samples, conditions{c, 1}, conditions{c, 2}, cfg);
    verifyLessThan(testCase, abs(mean(n)), 0.02, ...
        sprintf('%s m=%g is not symmetric around zero', ...
        conditions{c, 1}, conditions{c, 2}));
end
end

function testSeededNoiseIsReproducible(testCase)
cfg = testCase.TestData.cfg;
rng(7);
a = add_noise(ones(1000, 1), 10, 'gaussian', [], cfg);
rng(7);
b = add_noise(ones(1000, 1), 10, 'gaussian', [], cfg);
c = add_noise(ones(1000, 1), 10, 'gaussian', [], cfg);

verifyEqual(testCase, a, b);
verifyNotEqual(testCase, a, c);
end

function testLengthAndFinite(testCase)
cfg = testCase.TestData.cfg;
conditions = conditions_list(cfg);
for c = 1:size(conditions, 1)
    y = add_noise(zeros(1234, 1) + 0.5, 0, conditions{c, 1}, ...
        conditions{c, 2}, cfg);
    verifyEqual(testCase, numel(y), 1234);
    verifyTrue(testCase, all(isfinite(y)));
end
end

function testSilenceStaysSilent(testCase)
cfg = testCase.TestData.cfg;
conditions = conditions_list(cfg);
for c = 1:size(conditions, 1)
    y = add_noise(zeros(cfg.clip_samples, 1), 10, conditions{c, 1}, ...
        conditions{c, 2}, cfg);
    verifyEqual(testCase, y, zeros(cfg.clip_samples, 1));
    verifyTrue(testCase, all(isfinite(y)));
end
end

function testEmptyInputIsSafe(testCase)
cfg = testCase.TestData.cfg;
y = add_noise(zeros(0, 1), 10, 'gaussian', [], cfg);
verifyTrue(testCase, isempty(y));
end

% -------------------------------------------------------------------------
function conditions = conditions_list(cfg)
%One row per (model, m): Gaussian and Rayleigh ignore m, Nakagami uses each m.
conditions = {'gaussian', NaN; 'rayleigh', NaN};
for m = cfg.nakagami_m
    conditions(end + 1, :) = {'nakagami', m}; %#ok<AGROW>
end
end

% -------------------------------------------------------------------------
function D = ks_statistic(a, b)
%KS_STATISTIC  Largest gap between two empirical CDFs, no toolbox.
% Sort both samples, then walk through the pooled values. At each distinct
% value, the gap is |share of a <= value - share of b <= value|.
a = a(:);
b = b(:);
values = unique([a; b]);
% histcounts is base MATLAB. With -Inf at the start, the cumulative sum of
% the bins up to values(k) counts exactly the samples <= values(k).
edges = [-Inf; values(:); Inf];
ca = cumsum(histcounts(a, edges)) / numel(a);
cb = cumsum(histcounts(b, edges)) / numel(b);
% ca(k+1) and cb(k+1) are the CDF values at values(k); the last bin is +Inf.
D = max(abs(ca(1:end - 1) - cb(1:end - 1)));
end
