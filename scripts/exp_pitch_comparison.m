function exp_pitch_comparison()
%EXP_PITCH_COMPARISON  Autocorrelation vs cepstrum pitch on tones and speech.
%
%   Synthetic tones at SNR 20, 10 and 0 dB, plus a few clean test speech
%   clips. Writes results/tables/pitch_comparison.csv and
%   results/figures/pitch_comparison.png. MATLAB's pitch is used only when the
%   Audio Toolbox is installed (optional cross-check, DECISIONS.md section 2).

cfg = config();
rng(cfg.seed);

methods = {'autocorr', 'cepstrum'};
tones = [100, 150, 220, 300, 440];
snrs = [20, 10, 0];
has_audio_toolbox = ~isempty(which('pitch'));

rows = table();
t = (0:cfg.clip_samples - 1)' / cfg.fs;

for f0 = tones
    clean = sin(2 * pi * f0 * t);
    for snr_db = snrs
        x = add_noise_at_snr(clean, snr_db, cfg);
        x = x / max(abs(x));
        for m = 1:numel(methods)
            [f, voiced] = run_method(methods{m}, x, cfg);
            est = median(f(voiced));
            err = abs(est - f0) / f0 * 100;
            rows = [rows; make_row(methods{m}, sprintf('tone_%d', f0), ...
                snr_db, f0, est, err, mean(voiced))]; %#ok<AGROW>
        end
        if has_audio_toolbox
            [f0_est, ~] = pitch(x, cfg.fs);
            est = median(f0_est);
            rows = [rows; make_row('matlab_pitch', sprintf('tone_%d', f0), ...
                snr_db, f0, est, abs(est - f0) / f0 * 100, 1)]; %#ok<AGROW>
        end
    end
end

% A few clean speech clips from the test split (no true f0, so error = NaN).
paths = speech_test_clips(cfg, 3);
for k = 1:numel(paths)
    x = load_audio(paths{k}, cfg);
    for m = 1:numel(methods)
        [f, voiced] = run_method(methods{m}, x, cfg);
        rows = [rows; make_row(methods{m}, sprintf('speech_%d', k), ...
            NaN, NaN, median(f(voiced)), NaN, mean(voiced))]; %#ok<AGROW>
    end
end

writetable(rows, fullfile(cfg.tables_dir, 'pitch_comparison.csv'));
fprintf('Pitch comparison written to results/tables/pitch_comparison.csv\n');
if ~has_audio_toolbox
    fprintf('Audio Toolbox not available: MATLAB pitch cross-check skipped.\n');
end

% Figure: mean tone error vs SNR, and voiced ratio on speech.
fig = figure('Visible', 'off', 'Color', 'w');
subplot(1, 2, 1);
hold on;
for m = 1:numel(methods)
    means = zeros(size(snrs));
    for s = 1:numel(snrs)
        pick = strcmp(rows.method, methods{m}) & rows.snr_db == snrs(s) ...
            & ~isnan(rows.true_f0_hz);
        means(s) = mean(rows.error_percent(pick));
    end
    plot(snrs, means, '-o', 'LineWidth', 1.5);
end
set(gca, 'XDir', 'reverse');
xlabel('SNR (dB)');
ylabel('Mean absolute f0 error (%)');
title('Tone accuracy');
legend(methods, 'Location', 'northwest');
grid on;

subplot(1, 2, 2);
speech = rows(contains(rows.signal, 'speech'), :);
voiced_ratio = zeros(1, numel(methods));
for m = 1:numel(methods)
    pick = strcmp(speech.method, methods{m});
    voiced_ratio(m) = mean(speech.voiced_ratio(pick));
end
bar(voiced_ratio);
set(gca, 'XTick', 1:numel(methods), 'XTickLabel', methods);
ylabel('Voiced ratio');
ylim([0 1]);
title('Speech clips');
grid on;

saveas(fig, fullfile(cfg.figures_dir, 'pitch_comparison.png'));
close(fig);
end

% -------------------------------------------------------------------------
function [f, voiced] = run_method(name, x, cfg)
switch name
    case 'autocorr'
        [f, voiced] = pitch_autocorr(x, cfg);
    case 'cepstrum'
        [f, voiced] = pitch_cepstrum(x, cfg);
    otherwise
        error('exp_pitch_comparison:badMethod', 'Unknown method %s', name);
end
end

% -------------------------------------------------------------------------
function row = make_row(method, signal, snr_db, true_f0, est_f0, err, ratio)
row = table({method}, {signal}, snr_db, true_f0, est_f0, err, ratio, ...
    'VariableNames', {'method', 'signal', 'snr_db', 'true_f0_hz', ...
    'estimated_f0_hz', 'error_percent', 'voiced_ratio'});
end

% -------------------------------------------------------------------------
function x = add_noise_at_snr(x, snr_db, cfg)
% White Gaussian noise scaled so 10*log10(Psignal/Pnoise) = snr_db.
n = randn(cfg.clip_samples, 1);
n = n * sqrt(mean(x .^ 2) / (mean(n .^ 2) * 10 ^ (snr_db / 10)));
x = x + n;
end

% -------------------------------------------------------------------------
function paths = speech_test_clips(cfg, k)
T = readtable(cfg.labels_csv, 'TextType', 'string');
pick = find(T.class == "speech" & T.split == "test" & T.aug == 0);
pick = pick(1:min(k, numel(pick)));
paths = cell(numel(pick), 1);
for i = 1:numel(pick)
    paths{i} = fullfile(cfg.root, char(T.filepath(pick(i))));
end
end
