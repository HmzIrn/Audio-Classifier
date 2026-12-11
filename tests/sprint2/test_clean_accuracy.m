function tests = test_clean_accuracy
%TEST_CLEAN_ACCURACY  [DATA] Hard gate on the clean test split.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
verifyTrue(testCase, isfile(cfg.model_file), ...
    'models/classifier.mat missing: run scripts/s03_train.m');
testCase.TestData.cfg = cfg;
testCase.TestData.L = load(cfg.model_file);
end

function testGate(testCase)
cfg = testCase.TestData.cfg;
S = load(cfg.features_mat);
is_test = strcmp(S.split, 'test') & S.aug == 0;
[label, ~] = predict_features(S.X(is_test, :), testCase.TestData.L, cfg);
accuracy = mean(strcmp(label, cellstr(S.y(is_test))));

fprintf('\nClean test accuracy of the saved model: %.4f\n', accuracy);
if accuracy >= cfg.accuracy_target
    fprintf('Target %.2f met.\n', cfg.accuracy_target);
else
    fprintf('Target %.2f NOT met (hard gate is %.2f).\n', ...
        cfg.accuracy_target, cfg.accuracy_gate);
end

verifyGreaterThanOrEqual(testCase, accuracy, cfg.accuracy_gate);
end
