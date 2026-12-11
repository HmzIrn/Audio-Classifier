function n = noise_models(n_samples, model, m, cfg)
%NOISE_MODELS  Generate unit-variance noise for the robustness tests.
%
%   n = noise_models(n_samples, model, m, cfg)
%
%   model  'gaussian', 'rayleigh' or 'nakagami'
%   m      Nakagami shape parameter (ignored for the other models)
%
%   All generators return a column vector with variance about 1, so
%   add_noise only has to apply one scale factor to reach the target SNR.
%
%   The three models come from DECISIONS.md section 5:
%     gaussian  n = randn
%     rayleigh  n = r * s, where r is Rayleigh with E[r^2] = 1 and s is an
%               independent random sign +1/-1. The sign makes the noise
%               symmetric around zero, like the other two models.
%     nakagami  n = r * s, where r^2 is Gamma(shape m, scale 1/m) so that
%               E[r^2] = 1 (Omega = 1).
%
%   We do not have gamrnd (no Statistics toolbox), but the three m values
%   needed here are exact special cases of the gamma distribution:
%     m = 0.5: Gamma(1/2, 2) is Z^2 with Z ~ N(0,1), so g = randn.^2.
%     m = 1:   Gamma(1, 1) is Exp(1), so g = -log(rand).
%     m = 2:   Gamma(2, 1) is the sum of two Exp(1), so g = 0.5*(E1 + E2).
%   Each g has mean 1, which is the unit-variance rule.

if nargin < 4
    cfg = []; %#ok<NASGU>
end
if nargin < 3 || isempty(m)
    m = 1;
end

switch lower(model)
    case 'gaussian'
        n = randn(n_samples, 1);

    case 'rayleigh'
        % Inverse-CDF sampling: if U is uniform, -log(U) is exponential.
        % r = sqrt(-log(U)) is Rayleigh with E[r^2] = 1.
        r = sqrt(-log(rand(n_samples, 1)));
        n = r .* random_sign(n_samples);

    case 'nakagami'
        g = gamma_unit_mean(n_samples, m);
        r = sqrt(g);
        n = r .* random_sign(n_samples);

    otherwise
        error('noise_models:badModel', ...
            'Unknown noise model "%s". Use gaussian, rayleigh or nakagami.', model);
end
end

% -------------------------------------------------------------------------
function s = random_sign(n)
%RANDOM_SIGN  Independent +1 / -1 values, each with probability 1/2.
% rand > 0.5 gives a logical vector; 2*that-1 turns it into +1 / -1.
s = 2 * (rand(n, 1) > 0.5) - 1;
end

% -------------------------------------------------------------------------
function g = gamma_unit_mean(n, m)
%GAMMA_UNIT_MEAN  Gamma(shape m, scale 1/m) samples, mean 1, no toolbox.
switch m
    case 0.5
        % Chi-square with one degree of freedom: Gamma(1/2, 2).
        g = randn(n, 1) .^ 2;
    case 1
        % Exponential with mean 1: Gamma(1, 1).
        g = -log(rand(n, 1));
    case 2
        % Sum of two exponentials scaled by 1/2: Gamma(2, 1/2).
        g = 0.5 * (-log(rand(n, 1)) - log(rand(n, 1)));
    otherwise
        error('noise_models:badM', ...
            'Nakagami m must be 0.5, 1 or 2 (got %g).', m);
end
end
