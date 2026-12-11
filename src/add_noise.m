% ADD_NOISE  Add noise at an exact target SNR.
%
% Planned interface (DECISIONS.md section 6):
%   y = add_noise(x, snr_db, model, m, cfg)
%
% SNR is defined as 10*log10(Psignal/Pnoise), measured over the whole clip
% after normalization. The noise is scaled to hit the target exactly. A
% silent input must return silence without dividing by zero.
%
% Sprint 3 task. TODO sprint3: implement.
