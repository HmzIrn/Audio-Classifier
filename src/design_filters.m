function f = design_filters(cfg)
%DESIGN_FILTERS  Design the Butterworth band-pass used before features.
%
%   f = design_filters(cfg)
%
%   The band-pass keeps cfg.bp_low_hz to cfg.bp_high_hz. A Butterworth filter
%   has a flat passband and a smooth roll-off; order cfg.bp_order controls how
%   steep that roll-off is. The transfer function is converted to second-order
%   sections (SOS) because high-order polynomial coefficients are numerically
%   sensitive. The separate low-pass and high-pass designs are exported for
%   the report figures.
%
%   f.sos, f.g          band-pass sections and gain
%   f.sos_low, f.g_low  low-pass at cfg.bp_high_hz
%   f.sos_high, f.g_high high-pass at cfg.bp_low_hz
%   f.fs                sampling rate used for the design

nyq = cfg.fs / 2;   % Nyquist frequency: the highest representable frequency

% Band-pass: two cutoff edges, normalised to the Nyquist frequency.
[low, high] = butter(cfg.bp_order, ...
    [cfg.bp_low_hz, cfg.bp_high_hz] / nyq, 'bandpass');
[f.sos, f.g] = tf2sos(low, high);

% Separate designs, only for the report figures.
[bl, al] = butter(cfg.bp_order, cfg.bp_high_hz / nyq, 'low');
[f.sos_low, f.g_low] = tf2sos(bl, al);
[bh, ah] = butter(cfg.bp_order, cfg.bp_low_hz / nyq, 'high');
[f.sos_high, f.g_high] = tf2sos(bh, ah);

f.fs = cfg.fs;
end
