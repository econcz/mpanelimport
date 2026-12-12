function t = xu_tmask_(s, mask, F)
% XU_TMASK_ A period read with a mask of tformat(), like Stata's date(),
%   weekly(), monthly(), quarterly(), halfyearly() and yearly():
%   t = xu_tmask_(s, mask, F) returns the %t value of the text s for the
%   frequency F (365 for D, 52 for W, 12 for M, 4 for Q, 2 for H, 1 for
%   Y), or NaN. The mask lists the parts in their order, e.g. 'DMY',
%   'YMD', 'MY', 'YQ', 'YW'; '19Y' or '20Y' give the century of
%   two-digit years. The parts of s are runs of digits or letters (a month
%   may be a name, such as Jan or January); digits without separators,
%   such as 20200131, are split by the widths of the parts (Y 4, M D W 2,
%   Q H 1). This is a subset of Stata's rules.
t = NaN;
M = upper(mask);
cent = NaN;
c = regexp(M, '(\d\d)Y', 'tokens', 'once');
if ~isempty(c)
    cent = str2double(c{1}) * 100;
end
L = regexprep(M, '[^DMYWQH]', '');
switch F
    case 365, need = 'DMY';
    case 52,  need = 'YW';
    case 12,  need = 'YM';
    case 4,   need = 'YQ';
    case 2,   need = 'YH';
    otherwise, need = 'Y';
end
L = L(ismember(L, need));
if numel(unique(L)) ~= numel(L) || ~all(ismember(need, L))
    return
end
x = lower(s);
tk = regexp(x, '\d+|[a-z]+', 'match');
% letters other than month names (q, h, w, m, s) separate the parts
mon = {'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', ...
    'oct', 'nov', 'dec'};
keep = true(size(tk));
for i = 1:numel(tk)
    if isletter(tk{i}(1))
        keep(i) = any(L == 'M') && numel(tk{i}) >= 3 && ...
            any(strncmp(tk{i}, mon, 3));
    end
end
tk = tk(keep);
if numel(tk) == 1 && numel(L) > 1 && all(isstrprop(tk{1}, 'digit'))
    w = zeros(1, numel(L));
    for i = 1:numel(L)
        switch L(i)
            case 'Y'
                if isnan(cent), w(i) = 4; else, w(i) = 2; end
            case {'Q', 'H'}
                w(i) = 1;
            otherwise
                w(i) = 2;
        end
    end
    if sum(w) ~= numel(tk{1})
        return
    end
    e = cumsum(w);
    b = e - w + 1;
    tk = arrayfun(@(i) tk{1}(b(i):e(i)), 1:numel(L), 'UniformOutput', false);
end
if numel(tk) ~= numel(L)
    return
end
v = struct('D', NaN, 'M', NaN, 'Y', NaN, 'W', NaN, 'Q', NaN, 'H', NaN);
for i = 1:numel(L)
    if isletter(tk{i}(1))
        if L(i) ~= 'M', return; end
        v.M = find(strncmp(tk{i}(1:3), mon, 3), 1);
    else
        v.(L(i)) = str2double(tk{i});
        if L(i) == 'Y' && numel(tk{i}) <= 2
            if isnan(cent), return; end
            v.Y = cent + v.Y;
        end
    end
end
y = v.Y;
switch F
    case 365
        t = xu_time_('mdy', v.M, v.D, y);
    case 52
        if v.W >= 1 && v.W <= 52, t = (y - 1960) * 52 + v.W - 1; end
    case 12
        if v.M >= 1 && v.M <= 12, t = (y - 1960) * 12 + v.M - 1; end
    case 4
        if v.Q >= 1 && v.Q <= 4, t = (y - 1960) * 4 + v.Q - 1; end
    case 2
        if v.H >= 1 && v.H <= 2, t = (y - 1960) * 2 + v.H - 1; end
    otherwise
        t = y;
end
end
