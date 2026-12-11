function y = augment(x, cfg, gain_db, shift_s, semitones)
%AUGMENT  Make one augmented copy of a training clip.
%
%   y = augment(x, cfg)
%   y = augment(x, cfg, gain_db, shift_s, semitones)
%
%   The optional arguments let the unit tests request exact values. When they
%   are omitted, random values are drawn from the ranges in config.m:
%     gain     +/- cfg.aug_gain_db
%     shift    +/- cfg.aug_shift_s (circular, so length is preserved)
%     pitch    +/- cfg.aug_pitch_semitones
%
%   Augmentation is used for training data only. Validation and test clips
%   stay clean.

x = x(:);

if nargin < 3 || isempty(gain_db)
    gain_db = (2 * rand - 1) * cfg.aug_gain_db;
end
if nargin < 4 || isempty(shift_s)
    shift_s = (2 * rand - 1) * cfg.aug_shift_s;
end
if nargin < 5 || isempty(semitones)
    semitones = (2 * rand - 1) * cfg.aug_pitch_semitones;
end

% 1. Gain change in decibels.
y = x * 10 ^ (gain_db / 20);

% 2. Circular time shift. Circular means the samples that leave one end come
% back at the other end, so no samples are lost.
y = circshift(y, round(shift_s * cfg.fs));

% 3. Pitch shift. Length is preserved by pitch_shift.
y = pitch_shift(y, semitones, cfg);
end
