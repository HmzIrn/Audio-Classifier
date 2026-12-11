function make_report_figures()
%MAKE_REPORT_FIGURES  Generate the three Sprint 1 figures for the report.
%
%   Run once from the project root:
%       make_report_figures
%
%   Saves to results/figures/:
%     1. sprint1_waveforms_spectra.png  waveform + spectrum of one clip per class
%     2. sprint1_filter_response.png    band-pass magnitude and phase response
%     3. sprint1_filter_before_after.png spectrum of a clip before/after filtering
%
%   This script only reads existing data; it does not change labels.csv,
%   features.mat or any dataset file.

cfg = config();
rng(cfg.seed);
if ~isfolder(cfg.figures_dir)
    mkdir(cfg.figures_dir);
end

T = readtable(cfg.labels_csv, 'TextType', 'string');

%% Figure 1: one clean test clip per class -------------------------------
fig1 = figure('Name', 'Waveforms and spectra', 'Color', 'w', ...
    'Position', [100, 100, 1100, 800]);
tiledlayout(3, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

for c = 1:numel(cfg.classes)
    row = find(T.class == cfg.classes{c} & T.split == "test" & T.aug == 0, 1);
    x = load_audio(fullfile(cfg.root, char(T.filepath(row))), cfg);
    t = (0:numel(x) - 1) / cfg.fs;

    nexttile;
    plot(t, x, 'LineWidth', 0.8);
    grid on;
    xlim([0, cfg.clip_len]);
    ylim([-1.05, 1.05]);
    xlabel('Time (s)');
    ylabel('Amplitude');
    title(sprintf('%s: waveform', cfg.classes{c}));

    [f, mag_db] = one_sided_spectrum(x, cfg);
    nexttile;
    plot(f, mag_db, 'LineWidth', 0.8);
    grid on;
    xlim([0, cfg.fs / 2]);
    xlabel('Frequency (Hz)');
    ylabel('Magnitude (dB)');
    title(sprintf('%s: spectrum', cfg.classes{c}));
end
exportgraphics(fig1, fullfile(cfg.figures_dir, ...
    'sprint1_waveforms_spectra.png'), 'Resolution', 200);

%% Figure 2: filter magnitude and phase response -------------------------
filt = design_filters(cfg);
[H, w] = freqz(filt.sos, 8192, cfg.fs);
H = filt.g * H;

fig2 = figure('Name', 'Band-pass response', 'Color', 'w', ...
    'Position', [120, 120, 1000, 700]);
tiledlayout(2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

nexttile;
plot(w, 20 * log10(abs(H) + cfg.eps), 'LineWidth', 1.2);
grid on;
xlim([0, cfg.fs / 2]);
ylim([-60, 5]);
xlabel('Frequency (Hz)');
ylabel('Magnitude (dB)');
title(sprintf('Butterworth band-pass: %d-%d Hz, order %d', ...
    cfg.bp_low_hz, cfg.bp_high_hz, cfg.bp_order));

nexttile;
plot(w, unwrap(angle(H)) * 180 / pi, 'LineWidth', 1.2);
grid on;
xlim([0, cfg.fs / 2]);
xlabel('Frequency (Hz)');
ylabel('Phase (degrees)');
title('Phase response (forward filter; the backward pass cancels it)');
exportgraphics(fig2, fullfile(cfg.figures_dir, ...
    'sprint1_filter_response.png'), 'Resolution', 200);

%% Figure 3: spectrum before and after filtering --------------------------
% Use a real speech clip and add a small 20 Hz hum and 7.5 kHz hiss so the
% stopbands are easy to see in the report.
row = find(T.class == "speech" & T.split == "test" & T.aug == 0, 1);
x = load_audio(fullfile(cfg.root, char(T.filepath(row))), cfg);
t = (0:numel(x) - 1)' / cfg.fs;   % column, to match x
x_bad = x + 0.25 * sin(2 * pi * 20 * t) + 0.05 * sin(2 * pi * 7500 * t);
x_bad = x_bad / max(abs(x_bad));
x_ok = apply_bandpass(x_bad, cfg);
x_ok = x_ok / max(max(abs(x_ok)), cfg.eps);

[fb, mag_before] = one_sided_spectrum(x_bad, cfg);
[~, mag_after] = one_sided_spectrum(x_ok, cfg);

fig3 = figure('Name', 'Before and after filtering', 'Color', 'w', ...
    'Position', [140, 140, 1000, 600]);
plot(fb, mag_before, 'LineWidth', 1.1);
hold on;
plot(fb, mag_after, 'LineWidth', 1.1);
grid on;
xlim([0, cfg.fs / 2]);
xlabel('Frequency (Hz)');
ylabel('Magnitude (dB)');
legend('before filtering (with 20 Hz hum + 7.5 kHz hiss)', 'after filtering', ...
    'Location', 'southwest');
title('Spectrum before vs after the band-pass');
exportgraphics(fig3, fullfile(cfg.figures_dir, ...
    'sprint1_filter_before_after.png'), 'Resolution', 200);

fprintf('Figures written to %s\n', cfg.figures_dir);
end

% -------------------------------------------------------------------------
function [f, mag_db] = one_sided_spectrum(x, cfg)
%Hamming-windowed FFT, one-sided, in dB relative to the largest bin.
x = x(:);
win = hamming(numel(x), 'periodic');
X = fft(x .* win);
half = floor(numel(X) / 2) + 1;
X = X(1:half);
mag = abs(X);
mag = mag / max(max(mag), cfg.eps);
f = (0:half - 1)' * cfg.fs / numel(x);
mag_db = 20 * log10(mag + cfg.eps);
end
