function tests = test_labels_split
%TEST_LABELS_SPLIT  [DATA] Checks the split rules in data/labels.csv.
%
%   Run scripts/s01_build_dataset.m first. This test reads the real
%   labels file and the processed clips.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
verifyTrue(testCase, isfile(cfg.labels_csv), ...
    'data/labels.csv missing: run scripts/s01_build_dataset.m');
testCase.TestData.cfg = cfg;
testCase.TestData.T = readtable(cfg.labels_csv, 'TextType', 'string');
end

function testOnlyThreeClasses(testCase)
cfg = testCase.TestData.cfg;
T = testCase.TestData.T;

verifyTrue(testCase, all(ismember(T.class, string(cfg.classes))));
verifyEqual(testCase, sort(unique(T.class)).', sort(string(cfg.classes)));
end

function testNoDuplicateFilepaths(testCase)
T = testCase.TestData.T;
verifyEqual(testCase, numel(unique(T.filepath)), height(T));
end

function testNoSourceFileCrossesSplits(testCase)
% A source file (or any part of a joined clip) must live in exactly one split.
T = testCase.TestData.T;
map = containers.Map('KeyType', 'char', 'ValueType', 'char');
offenders = {};

for i = 1:height(T)
    parts = split(T.source_file(i), ';');
    for k = 1:numel(parts)
        key = char(strtrim(parts(k)));
        if strlength(key) == 0
            continue;
        end
        if isKey(map, key)
            if ~strcmp(map(key), char(T.split(i)))
                offenders{end + 1} = sprintf('%s (%s vs %s)', ...
                    key, map(key), char(T.split(i))); %#ok<AGROW>
            end
        else
            map(key) = char(T.split(i));
        end
    end
end

verifyEmpty(testCase, offenders, ...
    sprintf('Source files leak across splits: %s', strjoin(offenders, ', ')));
end

function testNoSpeakerCrossesSplits(testCase)
% LibriSpeech speaker ids look like 84-121123-0000.flac -> speaker "84".
T = testCase.TestData.T;
map = containers.Map('KeyType', 'char', 'ValueType', 'char');
offenders = {};

for i = 1:height(T)
    if T.class(i) ~= "speech"
        continue;
    end
    parts = split(T.source_file(i), ';');
    for k = 1:numel(parts)
        name = char(strtrim(parts(k)));
        tok = regexp(name, '^(\d+)-', 'tokens', 'once');
        if isempty(tok)
            continue;
        end
        key = tok{1};
        if isKey(map, key)
            if ~strcmp(map(key), char(T.split(i)))
                offenders{end + 1} = sprintf('%s (%s vs %s)', ...
                    key, map(key), char(T.split(i))); %#ok<AGROW>
            end
        else
            map(key) = char(T.split(i));
        end
    end
end

verifyEmpty(testCase, offenders, ...
    sprintf('Speakers leak across splits: %s', strjoin(offenders, ', ')));
end

function testNoiseFoldsMatchSplit(testCase)
cfg = testCase.TestData.cfg;
T = testCase.TestData.T;
noise = T(T.class == "noise", :);

for i = 1:height(noise)
    tok = regexp(char(noise.filepath(i)), 'fold(\d+)', 'tokens', 'once');
    verifyFalse(testCase, isempty(tok), ...
        sprintf('Noise row has no fold in path: %s', noise.filepath(i)));
    fold = str2double(tok{1});
    switch char(noise.split(i))
        case 'train'
            verifyTrue(testCase, ismember(fold, cfg.noise_train_folds));
        case 'val'
            verifyTrue(testCase, ismember(fold, cfg.noise_val_folds));
        case 'test'
            verifyTrue(testCase, ismember(fold, cfg.noise_test_folds));
        otherwise
            verifyTrue(testCase, false, 'Unknown split name');
    end
end
end

function testAugmentedRowsAreTrainOnly(testCase)
T = testCase.TestData.T;
verifyTrue(testCase, all(T.split(T.aug == 1) == "train"), ...
    'Augmented clips must only exist in the train split');
verifyFalse(testCase, any(T.aug(T.split ~= "train")));
end

function testClassCapsAndBalance(testCase)
cfg = testCase.TestData.cfg;
T = testCase.TestData.T;
clean = T(T.aug == 0, :);

for c = 1:numel(cfg.classes)
    n = sum(clean.class == string(cfg.classes{c}));
    verifyLessThanOrEqual(testCase, n, cfg.n_per_class, ...
        sprintf('%s has more than n_per_class clips', cfg.classes{c}));
end

for s = 1:numel(cfg.split_names)
    counts = zeros(1, numel(cfg.classes));
    for c = 1:numel(cfg.classes)
        counts(c) = sum(clean.class == string(cfg.classes{c}) & ...
            clean.split == string(cfg.split_names{s}));
    end
    verifyTrue(testCase, all(counts > 0), ...
        sprintf('Empty class in split %s', cfg.split_names{s}));
    % Balance: the largest class is at most 10% bigger than the smallest.
    verifyLessThanOrEqual(testCase, max(counts), 1.10 * min(counts), ...
        sprintf('Class imbalance in split %s: %s', cfg.split_names{s}, ...
        mat2str(counts)));
end
end

function testEveryFileExists(testCase)
cfg = testCase.TestData.cfg;
T = testCase.TestData.T;
missing = {};
for i = 1:height(T)
    if ~isfile(fullfile(cfg.root, char(T.filepath(i))))
        missing{end + 1} = char(T.filepath(i)); %#ok<AGROW>
    end
end
verifyEmpty(testCase, missing, ...
    sprintf('Missing processed files: %s', strjoin(missing, ', ')));
end
