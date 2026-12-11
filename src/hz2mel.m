function m = hz2mel(f)
%HZ2MEL  Convert frequency in Hz to the mel scale.
%
%   The mel scale follows how pitch is perceived: equal steps in mel sound
%   roughly equally spaced to the ear. The formula is the one fixed in
%   DECISIONS.md: mel = 2595 * log10(1 + f/700).
m = 2595 * log10(1 + f / 700);
end
