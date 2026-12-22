function y = deploy_domain_augment(x, cfg)
%DEPLOY_DOMAIN_AUGMENT  Synthetic microphone / room / channel copy.
%
%   y = deploy_domain_augment(x, cfg)
%
%   Training-only augmentation for the AZ3166 deployment model.  The project
%   corpora were recorded in different conditions, and the board microphone
%   has a very different low-frequency response and capture offset.  Each
%   call applies, with the probabilities and ranges in cfg.deploy_dom_aug:
%     - leading/trailing low-level room tone (often ~1 s on the board)
%     - coloured ambient noise
%     - mild/severe low-pass or band-pass channel response
%     - low-frequency spectral tilt (proximity / resonance effect)
%     - mild room reverb
%     - random circular clip offset
%
%   The output has the same length as x and is peak-normalized to [-1, 1].

if nargin < 2 || isempty(cfg)
    cfg = az3166_cfg();
end

A = cfg.deploy_dom_aug;
fs = cfg.fs;

x = double(x(:));
N = numel(x);
x = x - mean(x);
pk = max(abs(x));
if pk > 0
    x = x / pk;
end

%% 1. Leading / trailing near-silence + low-level room tone ---------------
if rand < A.silence_prob
    lead_s = A.silence_lead_min_s + ...
        rand * (A.silence_lead_max_s - A.silence_lead_min_s);
    trail_s = rand * A.silence_trail_max_s;
    if lead_s + trail_s > A.silence_total_max_s
        trail_s = max(0, A.silence_total_max_s - lead_s);
    end
    nl = round(lead_s * fs);
    nt = round(trail_s * fs);
    nkeep = N - nl - nt;
    nkeep_min = round(A.min_keep_s * fs);
    if nkeep < nkeep_min
        nkeep = nkeep_min;
    end
    tone_hz = A.tone_lpf_min_hz + ...
        rand * (A.tone_lpf_max_hz - A.tone_lpf_min_hz);
    [bt, at] = butter(A.colored_order, tone_hz / (fs / 2), 'low');
    tone = filter(bt, at, randn(nl + nt, 1));
    tone = tone / max(sqrt(mean(tone .^ 2)), eps);
    tone_db = A.tone_level_min_db + ...
        rand * (A.tone_level_max_db - A.tone_level_min_db);
    tone = tone * (10 ^ (tone_db / 20)) * pk;
    parts = [tone(1:nl); x(1:nkeep); tone(nl + 1:end)];
    y = zeros(N, 1);
    m = min(N, numel(parts));
    y(1:m) = parts(1:m);
    x = y;
end

%% 2. Ambient / room noise ------------------------------------------------
if rand < A.noise_prob
    snr_db = A.noise_snr_min_db + ...
        rand * (A.noise_snr_max_db - A.noise_snr_min_db);
    p_sig = mean(x .^ 2);
    if p_sig > 0
        n = randn(N, 1);
        if rand < A.noise_lpf_prob
            fc = A.noise_lpf_min_hz + ...
                rand * (A.noise_lpf_max_hz - A.noise_lpf_min_hz);
            [bn, an] = butter(A.colored_order, fc / (fs / 2), 'low');
            n = filter(bn, an, n);
        end
        p_n = mean(n .^ 2);
        if p_n > 0
            scale = sqrt(p_sig / (p_n * 10 ^ (snr_db / 10)));
            x = x + scale * n;
        end
    end
end

%% 3. Microphone / channel response --------------------------------------
r = rand;
p_mild = A.channel_lp_mild_prob;
p_severe = p_mild + A.channel_lp_severe_prob;
p_bp = p_severe + A.channel_bandpass_prob;
if r < p_mild
    fc = exp(log(A.channel_lp_mild_min_hz) + rand * ...
        (log(A.channel_lp_mild_max_hz) - log(A.channel_lp_mild_min_hz)));
    [b, a] = butter(A.lpf_order, fc / (fs / 2), 'low');
    x = filter(b, a, x);
elseif r < p_severe
    fc = exp(log(A.channel_lp_severe_min_hz) + rand * ...
        (log(A.channel_lp_severe_max_hz) - log(A.channel_lp_severe_min_hz)));
    [b, a] = butter(A.lpf_order, fc / (fs / 2), 'low');
    x = filter(b, a, x);
elseif r < p_bp
    f1 = A.channel_bp_low_min_hz + ...
        rand * (A.channel_bp_low_max_hz - A.channel_bp_low_min_hz);
    f2 = exp(log(A.channel_bp_high_min_hz) + rand * ...
        (log(A.channel_bp_high_max_hz) - log(A.channel_bp_high_min_hz)));
    [b, a] = butter(A.colored_order, [f1 f2] / (fs / 2), 'bandpass');
    x = filter(b, a, x);
end

if rand < A.tilt_prob
    fc = A.tilt_lpf_min_hz + ...
        rand * (A.tilt_lpf_max_hz - A.tilt_lpf_min_hz);
    [bl, al] = butter(A.colored_order, fc / (fs / 2), 'low');
    lp = filter(bl, al, x);
    beta = A.tilt_beta_min + rand * (A.tilt_beta_max - A.tilt_beta_min);
    x = x + beta * lp;
end

%% 4. Mild room reverb ----------------------------------------------------
if rand < A.reverb_prob
    rt = A.reverb_rt_min_s + rand * (A.reverb_rt_max_s - A.reverb_rt_min_s);
    L = max(8, round(rt * fs));
    h = randn(L, 1) .* exp(-(0:L - 1)' / (rt * fs / A.reverb_decay_div));
    h = [1; A.reverb_wet * h / max(sqrt(mean(h .^ 2)), eps)];
    x = conv(x, h);
    x = x(1:N);
end

%% 5. Optional random circular shift -------------------------------------
if rand < A.shift_prob
    x = circshift(x, round((2 * rand - 1) * A.shift_max_s * fs));
end

x = x - mean(x);
pk = max(abs(x));
if pk > 0
    x = x / pk;
end
y = x;
end
