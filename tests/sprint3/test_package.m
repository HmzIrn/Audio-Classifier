function tests = test_package
%TEST_PACKAGE  README, file sizes, classifier contents and the tiny run.
%
%   Toolbox reality: Signal Processing and Deep Learning are present;
%   Statistics and Machine Learning Toolbox is NOT installed. The README must
%   say so and must name the fallbacks.
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.cfg = config();
end

function testReadmeMentionsRequirements(testCase)
cfg = testCase.TestData.cfg;
readme = fullfile(cfg.root, 'README.md');
verifyTrue(testCase, isfile(readme), 'README.md is missing');
txt = lower(fileread(readme));

words = {'r2024b', 'run_all', 'classify_audio', 'signal processing', ...
    'deep learning', 'statistics and machine learning'};
for k = 1:numel(words)
    verifyTrue(testCase, contains(txt, words{k}), ...
        sprintf('README.md does not mention "%s"', words{k}));
end
end

function testNoLargeFilesOutsideRaw(testCase)
cfg = testCase.TestData.cfg;
limit = 50 * 1024 ^ 2;   % 50 MB

% Check the folders that go into the submission, not data/raw or data/processed.
folders = {'src', 'scripts', 'demo', 'models', 'results', 'tests', ...
    'docs', 'report'};
for f = 1:numel(folders)
    dir_path = fullfile(cfg.root, folders{f});
    if ~isfolder(dir_path)
        continue;
    end
    d = dir(fullfile(dir_path, '**', '*'));
    for k = 1:numel(d)
        if d(k).isdir
            continue;
        end
        p = fullfile(d(k).folder, d(k).name);
        verifyLessThan(testCase, d(k).bytes, limit, ...
            sprintf('File is larger than 50 MB: %s', p));
    end
end

% Root-level files (config, README, docs and so on).
d = dir(fullfile(cfg.root, '*'));
for k = 1:numel(d)
    if d(k).isdir || d(k).bytes == 0
        continue;
    end
    verifyLessThan(testCase, d(k).bytes, limit, ...
        sprintf('File is larger than 50 MB: %s', d(k).name));
end
end

function testRawDataIsGitignored(testCase)
cfg = testCase.TestData.cfg;
ignore = fileread(fullfile(cfg.root, '.gitignore'));
verifyTrue(testCase, contains(ignore, 'data/raw/'), ...
    '.gitignore must exclude data/raw/');
end

function testClassifierHasRequiredFields(testCase)
cfg = testCase.TestData.cfg;
verifyTrue(testCase, isfile(cfg.model_file), ...
    'models/classifier.mat is missing: run scripts/s03_train.m');
L = load(cfg.model_file);
required = {'mdl', 'mu', 'sigma', 'classes', 'version'};
for k = 1:numel(required)
    verifyTrue(testCase, isfield(L, required{k}), ...
        sprintf('classifier.mat is missing field %s', required{k}));
end
verifyEqual(testCase, L.classes, cfg.classes);
verifyEqual(testCase, numel(L.mu), cfg.N_FEATURES);
verifyEqual(testCase, numel(L.sigma), cfg.N_FEATURES);
end

function testTinyRunWorksAndDoesNotOverwriteRealFiles(testCase)
cfg = testCase.TestData.cfg;

% Record the real outputs before the tiny run.
real_files = {cfg.features_mat, cfg.model_file, cfg.labels_csv};
before = cell(numel(real_files), 1);
for k = 1:numel(real_files)
    d = dir(real_files{k});
    before{k} = [d.bytes, d.datenum];
end

% run_all prints a lot; capture it so the test log stays readable.
evalc('run_all()');

for k = 1:numel(real_files)
    d = dir(real_files{k});
    after = [d.bytes, d.datenum];
    verifyEqual(testCase, after, before{k}, ...
        sprintf('run_all modified %s', real_files{k}));
end

tiny = fullfile(cfg.root, 'tiny');
verifyTrue(testCase, isfile(fullfile(tiny, 'data', 'features.mat')));
verifyTrue(testCase, isfile(fullfile(tiny, 'models', 'classifier.mat')));
verifyTrue(testCase, isfile(fullfile(tiny, 'results', 'tables', ...
    'noise_robustness.csv')));
end
