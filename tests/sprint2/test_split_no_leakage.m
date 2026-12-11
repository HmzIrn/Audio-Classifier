function tests = test_split_no_leakage
%TEST_SPLIT_NO_LEAKAGE  [DATA] Checks the saved feature matrix's splits.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
verifyTrue(testCase, isfile(cfg.features_mat), ...
    'data/features.mat missing: run scripts/s02_extract_features.m');
testCase.TestData.cfg = cfg;
testCase.TestData.S = load(cfg.features_mat);
end

function testSourceSetsAreDisjoint(testCase)
S = testCase.TestData.S;
sets = cell(1, 3);
for s = 1:3
    tok = {};
    rows = strcmp(S.split, S.config_snapshot.split_names{s});
    for i = find(rows).'
        parts = split(S.source_file{i}, ';');
        tok = [tok; strtrim(parts)]; %#ok<AGROW>
    end
    sets{s} = unique(tok);
end
verifyEmpty(testCase, intersect(sets{1}, sets{2}));
verifyEmpty(testCase, intersect(sets{1}, sets{3}));
verifyEmpty(testCase, intersect(sets{2}, sets{3}));
end

function testAugmentedRowsAreTrainOnly(testCase)
S = testCase.TestData.S;
verifyFalse(testCase, any(S.aug(strcmp(S.split, 'val')) == 1));
verifyFalse(testCase, any(S.aug(strcmp(S.split, 'test')) == 1));
end

function testMatrixIsClean(testCase)
S = testCase.TestData.S;
cfg = testCase.TestData.cfg;
verifyEqual(testCase, size(S.X, 2), cfg.N_FEATURES);
verifyTrue(testCase, all(isfinite(S.X(:))));

for c = 1:numel(cfg.classes)
    is_test = strcmp(S.split, 'test') & S.aug == 0 & S.y == cfg.classes{c};
    verifyGreaterThanOrEqual(testCase, sum(is_test), 50, ...
        sprintf('class %s has too few test rows', cfg.classes{c}));
end
end
