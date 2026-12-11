function tests = test_train_models
%TEST_TRAIN_MODELS  Trains the SVM path on synthetic 3-class data.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
rng(cfg.seed);
testCase.TestData.cfg = cfg;
[Xtr, ytr, Xte, yte] = synthetic_data(cfg);
testCase.TestData.Xtr = Xtr;
testCase.TestData.ytr = ytr;
testCase.TestData.Xte = Xte;
testCase.TestData.yte = yte;
end

function testSyntheticAccuracy(testCase)
cfg = testCase.TestData.cfg;
model = train_models(testCase.TestData.Xtr, testCase.TestData.ytr, cfg, 'svm');
[label, conf] = predict_features(testCase.TestData.Xte, model, cfg);
accuracy = mean(strcmp(label, cellstr(testCase.TestData.yte)));
verifyGreaterThanOrEqual(testCase, accuracy, 0.90, ...
    sprintf('synthetic test accuracy is %.3f', accuracy));
verifyTrue(testCase, all(conf >= 0 & conf <= 1));
end

function testModelFieldsAndTrainOnlyScaling(testCase)
cfg = testCase.TestData.cfg;
Xtr = testCase.TestData.Xtr;
model = train_models(Xtr, testCase.TestData.ytr, cfg, 'svm');

for f = {'mdl', 'mu', 'sigma', 'classes', 'version'}
    verifyTrue(testCase, isfield(model, f{1}), ...
        sprintf('model struct is missing field %s', f{1}));
end
verifyEqual(testCase, model.mu, mean(Xtr, 1));
verifyEqual(testCase, model.classes, cfg.classes);
verifyEqual(testCase, model.classes, {'speech', 'music', 'noise'});
end

function testRetrainIsReproducible(testCase)
cfg = testCase.TestData.cfg;
m1 = train_models(testCase.TestData.Xtr, testCase.TestData.ytr, cfg, 'svm');
m2 = train_models(testCase.TestData.Xtr, testCase.TestData.ytr, cfg, 'svm');
[l1, c1] = predict_features(testCase.TestData.Xte, m1, cfg);
[l2, c2] = predict_features(testCase.TestData.Xte, m2, cfg);
verifyEqual(testCase, l1, l2);
verifyEqual(testCase, c1, c2, 'AbsTol', 1e-12);
end

% -------------------------------------------------------------------------
function [Xtr, ytr, Xte, yte] = synthetic_data(cfg)
% Three clearly different classes: a tone, a harmonic complex and noise.
n_train = 20;
n_test = 10;
t = (0:cfg.clip_samples - 1)' / cfg.fs;
Xtr = zeros(3 * n_train, cfg.N_FEATURES);
Xte = zeros(3 * n_test, cfg.N_FEATURES);
ytr = cell(3 * n_train, 1);
yte = cell(3 * n_test, 1);
rng(cfg.seed);

for c = 1:3
    for i = 1:n_train + n_test
        switch c
            case 1
                freq = 220 + 10 * i;
                x = sin(2 * pi * freq * t);
            case 2
                f0 = 110 + 5 * i;
                x = zeros(size(t));
                for h = 1:4
                    x = x + sin(2 * pi * f0 * h * t);
                end
            otherwise
                x = randn(cfg.clip_samples, 1);
        end
        f = extract_features(x, cfg);
        if i <= n_train
            Xtr((c - 1) * n_train + i, :) = f;
            ytr{(c - 1) * n_train + i} = cfg.classes{c};
        else
            Xte((c - 1) * n_test + (i - n_train), :) = f;
            yte{(c - 1) * n_test + (i - n_train)} = cfg.classes{c};
        end
    end
end
ytr = categorical(ytr, cfg.classes);
yte = categorical(yte, cfg.classes);
end
