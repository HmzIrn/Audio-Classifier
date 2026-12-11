function tests = test_demo_matches_pipeline
%TEST_DEMO_MATCHES_PIPELINE  Demo and batch pipeline must agree.
%
%   Any mismatch means the demo reimplemented a step (normalization,
%   resampling, filtering, feature order or scaling). The demo must call the
%   shared functions instead.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
testCase.TestData.cfg = cfg;
S = load(cfg.features_mat);
testCase.TestData.S = S;
testCase.TestData.model = load(cfg.model_file);

% Twenty test-split clips, spread over the three classes.
is_test = strcmp(S.split, 'test') & S.aug == 0;
idx = find(is_test);
counts = [7, 7, 6];
picked = [];
for c = 1:numel(cfg.classes)
    rows = idx(strcmp(cellstr(S.y(idx)), cfg.classes{c}));
    picked = [picked; rows(1:counts(c))]; %#ok<AGROW>
end
testCase.TestData.picked = picked;
end

function testTwentyOfTwenty(testCase)
cfg = testCase.TestData.cfg;
S = testCase.TestData.S;
model = testCase.TestData.model;
picked = testCase.TestData.picked;

n_match = 0;
for k = 1:numel(picked)
    i = picked(k);
    [batch_label, ~] = predict_features(S.X(i, :), model, cfg);
    p = fullfile(cfg.root, S.filepath{i});
    [~, demo_label] = evalc('classify_audio(p)');
    if strcmp(batch_label, demo_label)
        n_match = n_match + 1;
    else
        fprintf('MISMATCH %s: batch %s, demo %s\n', ...
            S.filepath{i}, batch_label, demo_label);
    end
end

verifyEqual(testCase, n_match, numel(picked), ...
    sprintf('Demo matched the batch pipeline for %d of %d clips', ...
    n_match, numel(picked)));
end
