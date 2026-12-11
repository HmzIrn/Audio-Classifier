function fb = mel_filterbank(cfg)
%MEL_FILTERBANK  Build the triangular mel filters.
%
%   fb = mel_filterbank(cfg) returns cfg.n_mels rows and cfg.nfft/2+1
%   columns. Each row is one triangular filter over the FFT frequency bins.
%   The filters are spaced evenly on the mel scale between cfg.mel_f_min and
%   cfg.mel_f_max, so low frequencies get finer resolution than high ones.
%   Every row peaks at 1; this keeps the later log and DCT well scaled.

n_bins = cfg.nfft / 2 + 1;

% Mel-spaced edges: n_mels + 2 edges make n_mels triangles.
mel_edges = linspace(hz2mel(cfg.mel_f_min), hz2mel(cfg.mel_f_max), cfg.n_mels + 2);
hz_edges = mel2hz(mel_edges);

% Convert Hz edges to FFT bin numbers (1-based, MATLAB indexing).
bin = floor((cfg.nfft + 1) * hz_edges / cfg.fs) + 1;
bin = max(1, min(n_bins, bin));

fb = zeros(cfg.n_mels, n_bins);
for m = 1:cfg.n_mels
    left = bin(m);
    center = bin(m + 1);
    right = bin(m + 2);

    % Rising edge of the triangle.
    if center > left
        fb(m, left:center) = ((left:center) - left) / (center - left);
    end
    % Falling edge of the triangle.
    if right > center
        fb(m, center:right) = (right - (center:right)) / (right - center);
    end

    % Normalise the peak to 1 (skip a filter that landed on one bin).
    peak = max(fb(m, :));
    if peak > 0
        fb(m, :) = fb(m, :) / peak;
    end
end
end
