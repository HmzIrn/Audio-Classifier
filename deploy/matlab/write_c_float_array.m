function write_c_float_array(fid, decl, values, per_line, fmt)
%WRITE_C_FLOAT_ARRAY  Write a C initializer list.
%
%   write_c_float_array(fid, 'static const float w[2][3]', W, 6)
%   write_c_float_array(fid, 'static const uint16_t idx[3]', v, 10, '%d')
%
%   A matrix gets one brace pair per row, which is what a C 2-D array
%   initializer expects and keeps -Wall quiet. Values are printed with %.9g,
%   which carries every float32 value exactly enough for a C compiler to
%   round back to the same float. There is no trailing "f" on purpose: "1f" is
%   not valid C, and a plain decimal constant already converts to float in an
%   initializer.

if nargin < 5
    fmt = '%.9g';
end

two_d = size(values, 1) > 1 && size(values, 2) > 1;
fprintf(fid, '%s = {\n', decl);
if two_d
    for r = 1:size(values, 1)
        sep = ',';
        if r == size(values, 1)
            sep = '';
        end
        fprintf(fid, '    {\n');
        write_row(fid, values(r, :), per_line, fmt);
        fprintf(fid, '    }%s\n', sep);
    end
else
    write_row(fid, reshape(values, 1, []), per_line, fmt);
end
fprintf(fid, '};\n\n');
end

% -------------------------------------------------------------------------
function write_row(fid, v, per_line, fmt)
for i = 1:numel(v)
    if mod(i - 1, per_line) == 0
        fprintf(fid, '        ');
    end
    fprintf(fid, fmt, v(i));
    if i < numel(v)
        fprintf(fid, ', ');
    end
    if mod(i, per_line) == 0 || i == numel(v)
        fprintf(fid, '\n');
    end
end
end
