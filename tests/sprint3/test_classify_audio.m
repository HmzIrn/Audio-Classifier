function tests = test_classify_audio
%TEST_CLASSIFY_AUDIO  The demo wrapper: output, speed and clear errors.
tests = functiontests(localfunctions);
end

function setup(testCase)
cfg = config();
testCase.TestData.cfg = cfg;
files = dir(fullfile(cfg.demo_samples_dir, '*.wav'));
testCase.TestData.files = files;
verifyGreaterThanOrEqual(testCase, numel(files), 8, ...
    'Expected at least 8 demo samples in demo/samples');
end

function testSamplesGiveValidOutput(testCase)
cfg = testCase.TestData.cfg;
files = testCase.TestData.files;
for k = 1:numel(files)
    p = fullfile(files(k).folder, files(k).name);
    t0 = tic;
    [~, label, conf] = evalc('classify_audio(p)');
    elapsed = toc(t0);
    verifyTrue(testCase, any(strcmp(cfg.classes, label)), ...
        sprintf('%s gave unknown label %s', files(k).name, label));
    verifyGreaterThanOrEqual(testCase, conf, 0);
    verifyLessThanOrEqual(testCase, conf, 1);
    verifyLessThan(testCase, elapsed, 5, ...
        sprintf('%s took %.1f s', files(k).name, elapsed));
    verifyTrue(testCase, ~isempty(label));
end
end

function testStereo44kHzMatchesMono(testCase)
%Resampling to 44.1 kHz and duplicating the channel must not change the
%answer for most samples. load_audio resamples and averages back to mono.
files = testCase.TestData.files;
n_match = 0;
for k = 1:numel(files)
    p = fullfile(files(k).folder, files(k).name);
    [~, label_mono] = evalc('classify_audio(p)');

    [x, fs] = audioread(p);
    if size(x, 2) > 1
        x = mean(x, 2);
    end
    x44 = resample(x, 44100, fs);
    stereo = [x44, x44];
    tmp = [tempname '.wav'];
    cleanup = onCleanup(@() delete_if_exists(tmp));
    audiowrite(tmp, stereo, 44100);
    [~, label_stereo] = evalc('classify_audio(tmp)');

    if strcmp(label_mono, label_stereo)
        n_match = n_match + 1;
    end
end
verifyGreaterThanOrEqual(testCase, n_match, 8, ...
    sprintf('Only %d of %d samples kept their label after resampling and stereo', ...
    n_match, numel(files)));
end

function testMissingFileGivesClearError(testCase)
missing = fullfile(tempdir, 'classify_audio_no_such_file.wav');
if isfile(missing)
    delete(missing);
end
verifyError(testCase, @() classify_audio(missing), ...
    'classify_audio:fileNotFound');
end

function testEmptyFileGivesClearError(testCase)
tmp = [tempname '.wav'];
cleanup = onCleanup(@() delete_if_exists(tmp));
fid = fopen(tmp, 'w');
fclose(fid);
verifyError(testCase, @() classify_audio(tmp), 'classify_audio:emptyFile');
end

function testNoArgumentGivesClearError(testCase)
verifyError(testCase, @() classify_audio(), 'classify_audio:noFile');
end

% -------------------------------------------------------------------------
function delete_if_exists(p)
if isfile(p)
    delete(p);
end
end
