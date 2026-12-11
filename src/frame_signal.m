function frames = frame_signal(x, cfg)
%FRAME_SIGNAL  Cut a signal into overlapping frames.
%
%   frames = frame_signal(x, cfg)
%
%   Each row is one frame of cfg.frame_len samples, and consecutive frames
%   start cfg.hop_len samples apart. There is no zero-padding at the end:
%   the number of frames is 1 + floor((N - frame_len) / hop_len), which is
%   exactly cfg.n_frames for a standard clip.

x = x(:);
n_frames = 1 + floor((numel(x) - cfg.frame_len) / cfg.hop_len);
if n_frames < 1
    error('frame_signal:tooShort', ...
        'Signal is shorter than one frame (%d samples).', cfg.frame_len);
end

% Build the frame index matrix: row = frame, column = sample inside frame.
idx = (0:cfg.frame_len - 1)' + (0:n_frames - 1) * cfg.hop_len + 1;
frames = x(idx).';
end
