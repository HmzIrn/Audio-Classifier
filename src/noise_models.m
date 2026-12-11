% NOISE_MODELS  Generate unit-variance noise for the robustness tests.
%
% Decisions (DECISIONS.md section 5):
%   gaussian: randn samples.
%   rayleigh: additive noise n[t] = r[t]*s[t], r Rayleigh (scale sqrt(1/2),
%             so E[r^2] = 1) and s an independent random +/-1 sign.
%   nakagami: same construction with r = sqrt(gamrnd(m, 1/m, ...)), m from
%             cfg.nakagami_m; m = 1 must statistically match Rayleigh.
% All generators produce unit-variance output before add_noise scales them.
%
% Sprint 3 task. TODO sprint3: implement.
