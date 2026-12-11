function s02_extract_features()
%S02_EXTRACT_FEATURES  Run the pipeline over labels.csv and save features.mat.
%
%   Reads data/labels.csv and data/processed/clips/*, calls
%   src/extract_features.m for every row, and saves data/features.mat with:
%     X              n x 63 feature matrix
%     y              n x 1 categorical, order speech / music / noise
%     split          n x 1 cellstr ('train' / 'val' / 'test')
%     source_file    n x 1 cellstr (may contain ';' for joined clips)
%     filepath       n x 1 cellstr relative to the project root
%     aug            n x 1 numeric flag (0 clean, 1 augmented)
%     feature_names  1 x 63 cellstr in the fixed order
%     config_snapshot  the config struct used for this run
%
%   Features are computed ONLY by src/extract_features.m, so this script and
%   the demo cannot drift apart. parfor is used when the Parallel Computing
%   Toolbox is available; otherwise the same loop runs serially.

cfg = config();
rng(cfg.seed);

if ~isfile(cfg.labels_csv)
    error('s02:noLabels', ...
        'data/labels.csv missing: run scripts/s01_build_dataset.m first');
end

T = readtable(cfg.labels_csv, 'TextType', 'string');
n = height(T);
X = zeros(n, cfg.N_FEATURES);
ok = false(n, 1);

paths = cell(n, 1);
for k = 1:n
    paths{k} = fullfile(cfg.root, char(T.filepath(k)));
end

fprintf('Extracting features for %d clips...\n', n);
t0 = tic;

if has_parallel_toolbox()
    try
        parfor k = 1:n
            [X(k, :), ok(k)] = one_clip(paths{k}, cfg);
        end
    catch err
        warning('s02:parforFallback', ...
            'parfor failed (%s); falling back to a serial loop.', err.message);
        for k = 1:n
            [X(k, :), ok(k)] = one_clip(paths{k}, cfg);
        end
    end
else
    for k = 1:n
        [X(k, :), ok(k)] = one_clip(paths{k}, cfg);
    end
end

elapsed = toc(t0);

% Drop rows whose audio could not be read, with a clear warning.
if any(~ok)
    warning('s02:skipped', 'Skipped %d unreadable clips.', sum(~ok));
end
X          = X(ok, :);
% y is categorical in the fixed class order, as DECISIONS.md specifies.
y          = categorical(T.class(ok), cfg.classes);
split      = cellstr(T.split(ok));
source_file = cellstr(T.source_file(ok));
filepath   = cellstr(T.filepath(ok));
aug        = T.aug(ok);
feature_names = cfg.feature_names;
config_snapshot = cfg;

save(cfg.features_mat, 'X', 'y', 'split', 'source_file', 'filepath', ...
    'aug', 'feature_names', 'config_snapshot', '-v7.3');

fprintf('\nfeatures.mat written: %s\n', cfg.features_mat);
fprintf('Feature matrix: %d x %d\n', size(X, 1), size(X, 2));
fprintf('%-8s %-6s %8s %8s\n', 'class', 'split', 'clean', 'aug');
for c = 1:numel(cfg.classes)
    for s = 1:numel(cfg.split_names)
        is_c = y == cfg.classes{c};
        is_s = strcmp(split, cfg.split_names{s});
        fprintf('%-8s %-6s %8d %8d\n', cfg.classes{c}, cfg.split_names{s}, ...
            sum(is_c & is_s & aug == 0), sum(is_c & is_s & aug == 1));
    end
end
is_noise = y == 'noise' & aug == 0;
n_concat = sum(is_noise & contains(source_file, ';'));
fprintf('Noise clean clips built by concatenation: %d of %d\n', ...
    n_concat, sum(is_noise));
fprintf('Runtime: %.1f s\n', elapsed);
end

% -------------------------------------------------------------------------
function [f, ok] = one_clip(path, cfg)
%Read one processed clip and return its 63 features.
ok = false;
f = zeros(1, cfg.N_FEATURES);
try
    [x, fs] = audioread(path);
    if size(x, 2) > 1
        x = mean(x, 2);
    end
    if fs ~= cfg.fs
        x = resample(x, cfg.fs, fs);
    end
    f = extract_features(x, cfg);
    ok = true;
catch err
    warning('s02:readFailed', 'Skipping %s: %s', path, err.message);
end
end

% -------------------------------------------------------------------------
function tf = has_parallel_toolbox()
tf = ~isempty(ver('parallel')) && license('test', 'Distrib_Computing_Toolbox');
end
