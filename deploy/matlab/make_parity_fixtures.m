function make_parity_fixtures(model_file)
%MAKE_PARITY_FIXTURES  Reference values for the host parity harness.
%
%   make_parity_fixtures()                       uses models/model_az3166_deploy.mat
%   make_parity_fixtures('models/other.mat')     uses another model struct
%
%   For each clip in demo/samples this writes one CSV row with the 63 features
%   and the 3 network probabilities that MATLAB computes. The C harness
%   (deploy/az3166/test_host) reads the same WAV files and must reproduce
%   those numbers within 1e-4.
%
%   The int16 samples come from audioread(..., 'native'), which returns the
%   samples exactly as they are stored in the file. That is the same buffer
%   the C WAV reader builds, so no rounding difference can hide a real
%   mismatch.

cfg = az3166_cfg();
if nargin < 1 || isempty(model_file)
    model_file = fullfile(cfg.models_dir, 'model_az3166_deploy.mat');
end
if ~isfile(model_file)
    model_file = fullfile(cfg.root, model_file);   % relative path given
end
M = load(model_file);
model = M.model;

clips = {'speech_test_1.wav', 'speech_test_2.wav', 'music_test_1.wav', ...
         'noise_test_1.wav', 'noise_test_2_snr10.wav'};

out_dir = fullfile(cfg.root, 'deploy', 'az3166', 'test_host', 'fixtures');
if ~isfolder(out_dir)
    mkdir(out_dir);
end
csv_path = fullfile(out_dir, 'parity_reference.csv');
fid = fopen(csv_path, 'w');
if fid < 0
    error('make_parity_fixtures:open', 'Cannot write %s', csv_path);
end

fprintf(fid, 'clip,expected,matlab_label');
for i = 1:cfg.N_FEATURES
    fprintf(fid, ',f%d', i);
end
fprintf(fid, ',p_speech,p_music,p_noise\n');

for c = 1:numel(clips)
    name = clips{c};
    path = fullfile(cfg.demo_samples_dir, name);
    [raw, fs] = audioread(path, 'native');
    if fs ~= cfg.fs
        error('make_parity_fixtures:rate', '%s is %d Hz, expected %d', ...
            name, fs, cfg.fs);
    end
    if size(raw, 2) > 1
        raw = int16(mean(double(raw), 2));
    end
    pcm = raw(:);
    if numel(pcm) ~= cfg.clip_samples
        error('make_parity_fixtures:length', '%s has %d samples, expected %d', ...
            name, numel(pcm), cfg.clip_samples);
    end

    f = deploy_features(pcm, cfg);
    Z = (f - model.mu) ./ model.sigma;
    P = double(model.mdl(Z.')).';           % 1 x 3 posterior

    expected = char(regexp(name, '^[a-z]+', 'match'));

    [~, idx] = max(P);
    fprintf(fid, '%s,%s,%s', name, expected, cfg.classes{idx});
    for i = 1:cfg.N_FEATURES
        fprintf(fid, ',%.10g', f(i));
    end
    for i = 1:numel(P)
        fprintf(fid, ',%.10g', P(i));
    end
    fprintf(fid, '\n');

    [~, idx] = max(P);
    fprintf('%-24s expected %-6s -> %-6s (%.4f)\n', name, expected, ...
        cfg.classes{idx}, P(idx));
end
fclose(fid);
fprintf('Wrote %s\n', csv_path);
end
