function s01_build_dataset(tiny_mode)
%S01_BUILD_DATASET  Build data/labels.csv and the processed 3 s clips.
%
%   s01_build_dataset()        full dataset (cfg.n_per_class clips per class)
%   s01_build_dataset(true)    tiny smoke test (cfg.tiny_n_per_class)
%
%   Rules from DECISIONS.md section 3:
%     - assign whole source files (or whole speakers) to splits FIRST
%     - cut 3 s segments after that, so no source leaks across splits
%     - noise: UrbanSound8K folds 1-7 / 8-9 / 10, excluding two classes
%     - music: seeded file-level split, one 3 s segment per selected track
%     - speech: seeded speaker-level split of LibriSpeech dev-clean
%     - short speech: join clips from the same split
%     - short noise: join clips of the same class and same fold
%     - at most cfg.n_per_class clean clips per class
%     - one augmented copy per training clip (train only)
%
%   labels.csv columns: filepath, source_file, class, split, segment_start_s, aug
%   For a joined clip, source_file holds the source filenames separated by ';'.

cfg = config();
rng(cfg.seed);
if nargin >= 1 && tiny_mode
    cfg.tiny = true;
end

if cfg.tiny
    n_per_class = cfg.tiny_n_per_class;
else
    n_per_class = cfg.n_per_class;
end
targets = split_targets(n_per_class, cfg.split_ratios);

% Start clean so stale clips from an old run cannot survive.
if isfolder(cfg.processed_clips_dir)
    rmdir(cfg.processed_clips_dir, 's');
end
mkdir(cfg.processed_clips_dir);

rows = struct('filepath', {}, 'source_file', {}, 'class', {}, ...
    'split', {}, 'segment_start_s', {}, 'aug', {});

rows = add_class_rows(rows, 'speech', n_per_class, targets, cfg);
rows = add_class_rows(rows, 'music',  n_per_class, targets, cfg);
rows = add_class_rows(rows, 'noise',  n_per_class, targets, cfg);

T = struct2table(rows);
writetable(T, cfg.labels_csv);

% Print a compact summary for the report and DECISIONS notes.
fprintf('\nlabels.csv written: %s\n', cfg.labels_csv);
fprintf('%-8s %-6s %8s %8s\n', 'class', 'split', 'clean', 'aug');
for c = 1:numel(cfg.classes)
    for s = 1:numel(cfg.split_names)
        is_c = strcmp(T.class, cfg.classes{c});
        is_s = strcmp(T.split, cfg.split_names{s});
        n_clean = sum(is_c & is_s & T.aug == 0);
        n_aug = sum(is_c & is_s & T.aug == 1);
        fprintf('%-8s %-6s %8d %8d\n', cfg.classes{c}, cfg.split_names{s}, n_clean, n_aug);
    end
end
is_noise = strcmp(T.class, 'noise') & T.aug == 0;
n_concat = sum(is_noise & contains(T.source_file, ';'));
fprintf('Noise clean clips built by concatenation: %d of %d\n', ...
    n_concat, sum(is_noise));
end

% -------------------------------------------------------------------------
function targets = split_targets(n, ratios)
%Target clean clip counts per split, with the remainder going to test.
targets = round(ratios * n);
targets(3) = n - targets(1) - targets(2);
end

% -------------------------------------------------------------------------
function rows = add_class_rows(rows, className, n_per_class, targets, cfg)
switch className
    case 'music'
        rows = add_music_rows(rows, n_per_class, targets, cfg);
    case 'speech'
        rows = add_speech_rows(rows, n_per_class, targets, cfg);
    case 'noise'
        rows = add_noise_rows(rows, n_per_class, targets, cfg);
end
end

% -------------------------------------------------------------------------
function rows = add_music_rows(rows, ~, targets, cfg)
%GTZAN: one 3 s segment from each selected track. Tracks are split first.
gt = dir(fullfile(cfg.gtzan_audio_dir, '*', '*.wav'));
paths = fullfile({gt.folder}', {gt.name}');
n = numel(paths);
order = randperm(n);
n_train = round(cfg.split_ratios(1) * n);
n_val = round(cfg.split_ratios(2) * n);
track_split = [repmat({'train'}, n_train, 1); repmat({'val'}, n_val, 1); ...
    repmat({'test'}, n - n_train - n_val, 1)];
track_split = track_split(order);

for s = 1:numel(cfg.split_names)
    split = cfg.split_names{s};
    idx = find(strcmp(track_split, split));
    idx = idx(randperm(numel(idx)));
    made = 0;
    k = 0;
    while made < targets(s) && k < numel(idx)
        k = k + 1;
        p = paths{idx(k)};
        try
            info = audioinfo(p);
            dur = info.TotalSamples / info.SampleRate;
            if dur < cfg.clip_len
                warning('s01:shortMusic', 'Skipping short music track: %s', p);
                continue;
            end
            % Any start in [0, dur - 3 s] is valid, in seconds.
            start_s = rand * (dur - cfg.clip_len);
            x = read_source(p, cfg);
            x = segment_clip(x, start_s, cfg);
        catch err
            warning('s01:readFailed', 'Skipping %s: %s', p, err.message);
            continue;
        end
        made = made + 1;
        rows = add_clip_rows(rows, x, base_name(p), start_s, 'music', split, made, cfg, '');
    end
    if made < targets(s)
        warning('s01:notEnough', 'Music %s: made %d of %d clips', split, made, targets(s));
    end
end
end

% -------------------------------------------------------------------------
function rows = add_speech_rows(rows, ~, targets, cfg)
%LibriSpeech: split whole speakers, then build clips from their utterances.
ls = dir(fullfile(cfg.speech_dir, '*', '*', '*.flac'));
paths = fullfile({ls.folder}', {ls.name}');
n = numel(paths);
speaker = cell(n, 1);
for k = 1:n
    speaker{k} = speaker_id(paths{k});
end
speakers = unique(speaker);
n_sp = numel(speakers);
sp_order = randperm(n_sp);
n_train = round(cfg.split_ratios(1) * n_sp);
n_val = round(cfg.split_ratios(2) * n_sp);
sp_split = [repmat({'train'}, n_train, 1); repmat({'val'}, n_val, 1); ...
    repmat({'test'}, n_sp - n_train - n_val, 1)];
sp_split = sp_split(sp_order);

for s = 1:numel(cfg.split_names)
    split = cfg.split_names{s};
    split_speakers = speakers(strcmp(sp_split, split));
    pool = find(ismember(speaker, split_speakers));
    pool = pool(randperm(numel(pool)));
    used = false(n, 1);
    made = 0;
    k = 0;
    while made < targets(s) && k < numel(pool)
        k = k + 1;
        first = pool(k);
        if used(first), continue; end
        used(first) = true;
        try
            info = audioinfo(paths{first});
            dur = info.TotalSamples / info.SampleRate;
            if dur >= cfg.clip_len
                % Any start in [0, dur - 3 s] is valid, in seconds.
                start_s = rand * (dur - cfg.clip_len);
                x = read_source(paths{first}, cfg);
                x = segment_clip(x, start_s, cfg);
                src = base_name(paths{first});
            else
                [x, srcs, used_extra] = concat_short(first, pool, paths, used, cfg);
                used(used_extra) = true;
                src = strjoin(srcs, ';');
                start_s = 0;
            end
        catch err
            warning('s01:readFailed', 'Skipping %s: %s', paths{first}, err.message);
            continue;
        end
        made = made + 1;
        rows = add_clip_rows(rows, x, src, start_s, 'speech', split, made, cfg, '');
    end
    if made < targets(s)
        warning('s01:notEnough', 'Speech %s: made %d of %d clips', split, made, targets(s));
    end
end
end

% -------------------------------------------------------------------------
function rows = add_noise_rows(rows, ~, targets, cfg)
%UrbanSound8K: folds decide the split; short clips join within class+fold.
T = readtable(cfg.urbansound_metadata_csv, 'VariableNamingRule', 'preserve');
T = T(~ismember(T.class, cfg.urbansound_exclude), :);
n = height(T);
paths = cell(n, 1);
fold = zeros(n, 1);
urban_class = cell(n, 1);
for k = 1:n
    fold(k) = T.fold(k);
    urban_class{k} = T.class{k};
    paths{k} = fullfile(cfg.urbansound_audio_dir, sprintf('fold%d', fold(k)), ...
        T.slice_file_name{k});
end

fold_sets = {cfg.noise_train_folds, cfg.noise_val_folds, cfg.noise_test_folds};
for s = 1:numel(cfg.split_names)
    split = cfg.split_names{s};
    pool = find(ismember(fold, fold_sets{s}));
    pool = pool(randperm(numel(pool)));
    used = false(n, 1);
    made = 0;
    k = 0;
    while made < targets(s) && k < numel(pool)
        k = k + 1;
        first = pool(k);
        if used(first), continue; end
        used(first) = true;
        try
            info = audioinfo(paths{first});
            dur = info.TotalSamples / info.SampleRate;
            if dur >= cfg.clip_len
                % Any start in [0, dur - 3 s] is valid, in seconds.
                start_s = rand * (dur - cfg.clip_len);
                x = read_source(paths{first}, cfg);
                x = segment_clip(x, start_s, cfg);
                src = base_name(paths{first});
            else
                % Candidates must share class and fold, which also preserves
                % the fold-based split.
                same = find(strcmp(urban_class, urban_class{first}) & fold == fold(first));
                [x, srcs, used_extra] = concat_short(first, same, paths, used, cfg);
                used(used_extra) = true;
                src = strjoin(srcs, ';');
                start_s = 0;
            end
        catch err
            warning('s01:readFailed', 'Skipping %s: %s', paths{first}, err.message);
            continue;
        end
        made = made + 1;
        rows = add_clip_rows(rows, x, src, start_s, 'noise', split, made, cfg, ...
            sprintf('fold%d', fold(first)));
    end
    if made < targets(s)
        warning('s01:notEnough', 'Noise %s: made %d of %d clips', split, made, targets(s));
    end
end
end

% -------------------------------------------------------------------------
function [x, sources, used_idx] = concat_short(first, pool, paths, used, cfg)
%Build a 3 s clip by joining short source clips from the same split/group.
x = read_source(paths{first}, cfg);
x = x(:);
sources = {base_name(paths{first})};
used_idx = first;

max_pad = round(cfg.max_zero_pad_fraction * cfg.clip_samples);
tries = 0;
while numel(x) < cfg.clip_samples - max_pad && tries < cfg.concat_max_attempts
    tries = tries + 1;
    avail = pool(~used(pool));
    if isempty(avail)
        avail = pool;   % reuse only if the group is tiny
    end
    avail = avail(avail ~= first);
    if isempty(avail)
        break;
    end
    j = avail(randi(numel(avail)));
    try
        y = read_source(paths{j}, cfg);
    catch err
        warning('s01:readFailed', 'Skipping joined source %s: %s', paths{j}, err.message);
        pool(pool == j) = [];
        continue;
    end
    need = cfg.clip_samples - numel(x);
    x = [x; y(1:min(need, numel(y)))]; %#ok<AGROW>
    sources{end + 1} = base_name(paths{j}); %#ok<AGROW>
    used_idx(end + 1) = j; %#ok<AGROW>
    used(j) = true;
end

% A little zero padding is allowed; anything longer is a warning.
if numel(x) < cfg.clip_samples
    x = [x; zeros(cfg.clip_samples - numel(x), 1)];
end
x = x(1:cfg.clip_samples);
end

% -------------------------------------------------------------------------
function x = segment_clip(x, start_s, cfg)
%Take a 3 s slice starting at start_s seconds, padding only if necessary.
first = round(start_s * cfg.fs) + 1;
last = first + cfg.clip_samples - 1;
if last <= numel(x)
    x = x(first:last);
else
    x = x(first:end);
    x = [x; zeros(cfg.clip_samples - numel(x), 1)];
end
end

% -------------------------------------------------------------------------
function x = read_source(path, cfg)
%Read a source file at cfg.fs, mono, WITHOUT fixing the length.
[x, fs] = audioread(path);
if size(x, 2) > 1
    x = mean(x, 2);
end
x = double(x(:));
if fs ~= cfg.fs
    x = resample(x, cfg.fs, fs);
end
end

% -------------------------------------------------------------------------
function rows = add_clip_rows(rows, x, source, start_s, className, split, idx, cfg, fold)
%Normalise, write the clean clip, and add its train-only augmented copy.
x = x(:) - mean(x);
peak = max(abs(x));
if peak > 0
    x = x / peak;
end

rel = write_clip(x, className, split, idx, 0, fold, cfg);
rows(end + 1) = make_row(rel, source, className, split, start_s, 0);

if strcmp(split, 'train') && cfg.use_augment
    y = augment(x, cfg);
    rel_aug = write_clip(y, className, split, idx, 1, fold, cfg);
    rows(end + 1) = make_row(rel_aug, source, className, split, start_s, 1);
end
end

% -------------------------------------------------------------------------
function rel = write_clip(x, className, split, idx, aug, fold, cfg)
% Keep the stored path relative to the project root so s02 can rebuild it
% with fullfile(cfg.root, filepath). In tiny mode the clips live under
% tiny/data/processed/clips instead of data/processed/clips.
rel_dir = strrep(cfg.processed_clips_dir, [cfg.root filesep], '');
sub = fullfile(rel_dir, className, split);
if strcmp(className, 'noise') && ~isempty(fold)
    sub = fullfile(sub, fold);
end
full_dir = fullfile(cfg.root, sub);
if ~isfolder(full_dir)
    mkdir(full_dir);
end
name = sprintf('%s_%s_%05d_aug%d.wav', className, split, idx, aug);
rel = fullfile(sub, name);

% Keep the peak just below 1 so WAV writing never clips. Features are
% amplitude invariant, so this does not change the classification.
peak = max(abs(x));
if peak > 0
    x = 0.99 * x / peak;
end
audiowrite(fullfile(cfg.root, rel), x, cfg.fs);
end

% -------------------------------------------------------------------------
function row = make_row(filepath, source, className, split, start_s, aug)
row = struct('filepath', filepath, 'source_file', source, ...
    'class', className, 'split', split, ...
    'segment_start_s', start_s, 'aug', aug);
end

% -------------------------------------------------------------------------
function b = base_name(path)
[~, name, ext] = fileparts(path);
b = [name, ext];
end

% -------------------------------------------------------------------------
function s = speaker_id(path)
b = base_name(path);
tok = regexp(b, '^(\d+)-', 'tokens', 'once');
if isempty(tok)
    s = 'unknown';
else
    s = tok{1};
end
end
