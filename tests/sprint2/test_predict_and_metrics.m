function tests = test_predict_and_metrics
%TEST_PREDICT_AND_METRICS  Prediction interface and the metrics function.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
rng(cfg.seed);
testCase.TestData.cfg = cfg;

% Small synthetic training set: a tone, a harmonic complex and noise.
t = (0:cfg.clip_samples - 1)' / cfg.fs;
X = zeros(30, cfg.N_FEATURES);
y = cell(30, 1);
for c = 1:3
    for i = 1:10
        switch c
            case 1
                x = sin(2 * pi * (220 + 10 * i) * t);
            case 2
                x = zeros(size(t));
                for h = 1:4
                    x = x + sin(2 * pi * (110 + 5 * i) * h * t);
                end
            otherwise
                x = randn(cfg.clip_samples, 1);
        end
        X((c - 1) * 10 + i, :) = extract_features(x, cfg);
        y{(c - 1) * 10 + i} = cfg.classes{c};
    end
end
model = train_models(X, categorical(y, cfg.classes), cfg, 'svm');
testCase.TestData.model = model;
end

function testPredictClipOutput(testCase)
cfg = testCase.TestData.cfg;
[x, ~] = make_tone(440, 3.0);
[label, conf] = predict_clip(x, testCase.TestData.model, cfg);
verifyTrue(testCase, any(strcmp(cfg.classes, label)));
verifyGreaterThanOrEqual(testCase, conf, 0);
verifyLessThanOrEqual(testCase, conf, 1);
end

function testSaveLoadRoundTrip(testCase)
cfg = testCase.TestData.cfg;
model = testCase.TestData.model;
[x, ~] = make_tone(300, 3.0);
[label1, conf1] = predict_clip(x, model, cfg);

tmp = [tempname '.mat'];
cleanup = onCleanup(@() delete_if_exists(tmp));
save(tmp, 'model');
L = load(tmp);
[label2, conf2] = predict_clip(x, L.model, cfg);

verifyEqual(testCase, label1, label2);
verifyEqual(testCase, conf1, conf2, 'AbsTol', 1e-12);
end

function testMetricsOnHandBuiltMatrix(testCase)
C = [8 1 1; 2 7 1; 0 1 9];
m = metrics(C);

accuracy = 24 / 30;
precision = [8 / 10; 7 / 9; 9 / 11];
recall = [8 / 10; 7 / 10; 9 / 10];
f1 = 2 * precision .* recall ./ (precision + recall);

verifyEqual(testCase, m.accuracy, accuracy, 'AbsTol', 1e-12);
verifyEqual(testCase, m.confusion, C);
verifyEqual(testCase, m.precision, precision, 'AbsTol', 1e-12);
verifyEqual(testCase, m.recall, recall, 'AbsTol', 1e-12);
verifyEqual(testCase, m.f1, f1, 'AbsTol', 1e-12);
end

% -------------------------------------------------------------------------
function delete_if_exists(p)
if isfile(p)
    delete(p);
end
end
