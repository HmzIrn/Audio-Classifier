function run_all()
%RUN_ALL  Run the whole pipeline from s01 to s05 in tiny mode.
%
%   This is the smoke test: about cfg.tiny_n_per_class clips per class, so it
%   finishes in a few minutes and proves that every stage still connects.
%
%   All outputs go to tiny/ (tiny/data, tiny/models, tiny/results). The real
%   data/labels.csv, data/features.mat, models/ and results/ are NOT touched.
%   The override is read by config.m from the AUDIO_TINY_ROOT environment
%   variable, so every script sees the same temporary paths.

cfg = config();
rng(cfg.seed);
tiny_root = fullfile(cfg.root, 'tiny');
setenv('AUDIO_TINY_ROOT', tiny_root);
cleanup = onCleanup(@() setenv('AUDIO_TINY_ROOT', '')); %#ok<NASGU>

if isfolder(tiny_root)
    rmdir(tiny_root, 's');
end
mkdir(tiny_root);

fprintf('=== run_all (tiny): %d clips per class ===\n', cfg.tiny_n_per_class);
fprintf('Outputs go to %s\n\n', tiny_root);

fprintf('--- s01 build dataset ---\n');
s01_build_dataset(true);

fprintf('\n--- s02 features ---\n');
s02_extract_features();

fprintf('\n--- s03 train ---\n');
s03_train();

fprintf('\n--- s04 evaluate ---\n');
s04_evaluate();

fprintf('\n--- s05 noise robustness ---\n');
s05_noise_robustness();

fprintf('\n=== run_all (tiny) finished without error ===\n');
fprintf('Check %s\n', tiny_root);
end
