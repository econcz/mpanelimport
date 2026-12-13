function [r0, c0, r1, c1] = xu_range_(rng, nr, nc)
% XU_RANGE_ Check both endpoints against the sheet before allocating a grid.
rng = upper(strtrim(rng));
if isempty(rng)
    error('panelimport:r198', 'invalid cellrange()');
end
if rng(1) == ':', rng = ['A1', rng]; end
% MATLAB does not return tokens nested in an optional capture group.
parts = regexp(rng, ':', 'split');
if numel(parts) > 2
    error('panelimport:r198', 'invalid cellrange()');
end
[r0, c0] = cell_(parts{1});
r1 = nr; c1 = nc;
if numel(parts) == 2
    [r1, c1] = cell_(parts{2});
end
if r0 < 1 || r1 < r0 || c1 < c0 || r1 > nr || c1 > nc
    error('panelimport:r198', 'invalid cellrange() or range outside worksheet');
end
end

function [r, c] = cell_(s)
t = regexp(s, '^([A-Z]{1,3})0*([0-9]{1,7})$', 'tokens', 'once');
if isempty(t)
    error('panelimport:r198', 'invalid cellrange()');
end
r = str2double(t{2});
l = t{1};
c = 0;
for i = 1:numel(l)
    c = c * 26 + double(l(i)) - 64;
end
end
