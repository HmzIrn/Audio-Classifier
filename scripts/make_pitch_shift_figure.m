function make_pitch_shift_figure()
%MAKE_PITCH_SHIFT_FIGURE  Before/after spectrum of a pitch-shifted tone.
%
%   Shifts a 300 Hz tone up by 7 semitones and plots the magnitude spectrum
%   before and after. The length is unchanged, so the peak must move from
%   300 Hz to 300*2^(7/12) = 449.0 Hz. Writes
%   results/figures/pitch_shift_spectrum.png.

cfg = config();
rng(cfg.seed);

[x, fs] = make_tone(300, cfg.clip_len);
y = pitch_shift(x, 7, cfg);
expected = 300 * 2 ^ (7 / 12);

n = numel(x);
f_axis = (0:n - 1)' * fs / n;
X = abs(fft(x)) / n;
Y = abs(fft(y)) / n;
half = 1:floor(n / 2);

fig = figure('Visible', 'off', 'Color', 'w');
plot(f_axis(half), X(half), 'LineWidth', 1.2);
hold on;
plot(f_axis(half), Y(half), 'LineWidth', 1.2);
xline(300, '--', '300 Hz');
xline(expected, '--', sprintf('%.1f Hz', expected));
xlim([0 1000]);
xlabel('Frequency (Hz)');
ylabel('Magnitude');
title('Pitch shift: 300 Hz tone, +7 semitones (length preserved)');
legend({'before', 'after'}, 'Location', 'northeast');
grid on;
saveas(fig, fullfile(cfg.figures_dir, 'pitch_shift_spectrum.png'));
close(fig);
fprintf('Pitch-shift figure written to results/figures/pitch_shift_spectrum.png\n');
end
