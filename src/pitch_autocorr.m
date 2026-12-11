% PITCH_AUTOCORR  Estimate pitch with the autocorrelation method (primary).
%
% Decisions (DECISIONS.md section 2): frame 40 ms, hop 10 ms, search 60-500 Hz.
% A frame is voiced when the normalized autocorrelation peak (peak divided by
% lag-0 value) is >= cfg.voicing_acf_threshold and the frame RMS is above
% cfg.voicing_rms_threshold. Returns f0 per frame (0 when unvoiced) and a
% voiced flag per frame.
%
% Sprint 2 task. TODO sprint2: implement.
