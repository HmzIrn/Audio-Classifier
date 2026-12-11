function f = mel2hz(m)
%MEL2HZ  Convert the mel scale back to frequency in Hz.
%
%   Inverse of hz2mel: f = 700 * (10^(m/2595) - 1).
f = 700 * (10 .^ (m / 2595) - 1);
end
