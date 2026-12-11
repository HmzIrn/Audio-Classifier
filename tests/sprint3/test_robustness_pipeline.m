function tests = test_robustness_pipeline
%TEST_ROBUSTNESS_PIPELINE  Table shape, clean reference and SNR sanity.
%
%   Uses a tiny synthetic test set so the test never needs the real data and
%   finishes quickly.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
rng(cfg.seed);
testCase.TestData.cfg = cfg;

% Small synthetic set, 3 clips per class. This test checks the robustness
% logic (features recomputed after noise, table shape, SNR sanity), not model
% generalization, so the model is trained on the same clips, plus noisy
% copies at 20 and 10 dB so it is not brittle at the top of the SNR range.
clips = cell(9, 1);
ytrue = cell(9, 1);
Xclean = zeros(9, cfg.N_FEATURES);
for c = 1:3
    for i = 1:3
        k = (c - 1) * 3 + i;
        x = make_clip(cfg.classes{c}, i, cfg);
        clips{k} = x;
        ytrue{k} = cfg.classes{c};
        Xclean(k, :) = extract_features(x, cfg);
    end
end
Xtrain = Xclean;
ytrain = ytrue;
for snr = [20, 10]
    Xn = zeros(9, cfg.N_FEATURES);
    for k = 1:9
        Xn(k, :) = extract_features(add_noise(clips{k}, snr, ...
            'gaussian', [], cfg), cfg);
    end
    Xtrain = [Xtrain; Xn]; %#ok<AGROW>
    ytrain = [ytrain; ytrue]; %#ok<AGROW>
end
model = train_models(Xtrain, categorical(ytrain, cfg.classes), cfg, 'svm');

testCase.TestData.model = model;
testCase.TestData.clips = clips;
testCase.TestData.ytrue = ytrue;
testCase.TestData.Xclean = Xclean;
end

function testTableShape(testCase)
cfg = testCase.TestData.cfg;
T = run_eval(testCase);

n_conditions = numel(cfg.noise_models) - 1 + numel(cfg.nakagami_m);
expected_rows = numel(cfg.snr_db_list) * 2 * n_conditions;
verifyEqual(testCase, height(T), expected_rows);
verifyEqual(testCase, T.Properties.VariableNames, ...
    {'model', 'm', 'snr_db', 'use_filter', 'accuracy'});
verifyTrue(testCase, all(T.accuracy >= 0 & T.accuracy <= 1));
verifyEqual(testCase, sort(unique(T.use_filter)), [0; 1]);
verifyEqual(testCase, unique(T.snr_db)', sort(cfg.snr_db_list));
end

function testCleanAccuracyMatchesBatch(testCase)
%The robustness code reports the same noise-free accuracy as the batch
%pipeline on the same rows.
cfg = testCase.TestData.cfg;
model = testCase.TestData.model;
Xclean = testCase.TestData.Xclean;
ytrue = testCase.TestData.ytrue;

[label, ~] = predict_features(Xclean, model, cfg);
expected = mean(strcmp(label, ytrue));

[~, clean] = evaluate_noise_robustness(testCase.TestData.clips, ytrue, ...
    Xclean, model, cfg);
verifyEqual(testCase, clean, expected, 'AbsTol', 1e-12);
end

function testSnrExtremes(testCase)
%20 dB should stay close to clean; -5 dB Gaussian must not be better than
%20 dB Gaussian (a monotone sanity check at the two ends of the range).
cfg = testCase.TestData.cfg;
T = run_eval(testCase);
[~, clean] = evaluate_noise_robustness(testCase.TestData.clips, ...
    testCase.TestData.ytrue, testCase.TestData.Xclean, ...
    testCase.TestData.model, cfg);

for flag = [0, 1]
    row20 = strcmp(T.model, 'gaussian') & T.use_filter == flag & T.snr_db == 20;
    rowm5 = strcmp(T.model, 'gaussian') & T.use_filter == flag & T.snr_db == -5;
    verifyLessThanOrEqual(testCase, abs(T.accuracy(row20) - clean), 0.15, ...
        sprintf('20 dB Gaussian is far from clean (filter=%d)', flag));
    verifyLessThanOrEqual(testCase, T.accuracy(rowm5), T.accuracy(row20), ...
        sprintf('-5 dB is better than 20 dB (filter=%d)', flag));
end
end

% -------------------------------------------------------------------------
function T = run_eval(testCase)
T = evaluate_noise_robustness(testCase.TestData.clips, ...
    testCase.TestData.ytrue, testCase.TestData.Xclean, ...
    testCase.TestData.model, testCase.TestData.cfg);
end

% -------------------------------------------------------------------------
function x = make_clip(className, variant, cfg)
%Three simple synthetic sounds, one per class, 3 s long.
t = (0:cfg.clip_samples - 1)' / cfg.fs;
switch className
    case 'speech'
        f0 = 110 + 7 * variant;
        x = zeros(size(t));
        for h = 1:5
            x = x + (1 / h) * sin(2 * pi * f0 * h * t + variant);
        end
        x = x .* (0.6 + 0.4 * sin(2 * pi * 3 * t));
    case 'music'
        x = sin(2 * pi * (220 + 5 * variant) * t) + ...
            0.7 * sin(2 * pi * 330 * t) + ...
            0.5 * sin(2 * pi * 440 * t);
        x = x .* (0.7 + 0.3 * sin(2 * pi * 1.5 * t));
    otherwise
        rng(100 + variant);
        x = randn(size(t));
end
x = x - mean(x);
x = x / max(abs(x));
end
