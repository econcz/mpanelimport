function [G, vn] = xu_dta_(f)
% XU_DTA_ A Stata dataset as a grid of strings, as xtimportu reads it
%   after use: [G, vn] = xu_dta_(f) returns the values (strings as they
%   are; numbers as Stata's %21.0g, or the %t format of a date variable;
%   missing values empty) and the variable names vn. Formats 117, 118
%   and 119 (Stata 13 and later) and 113, 114 and 115 (Stata 8 to 12) are
%   read; value labels and characteristics are not used.
fid = fopen(f, 'r');
if fid < 0
    error('panelimport:r601', 'file %s not found', f);
end
a = fread(fid, Inf, 'uint8=>uint8')';
fclose(fid);
if numel(a) >= 11 && strcmp(char(a(1:11)), '<stata_dta>')
    [G, vn] = new_(a);
elseif ~isempty(a) && any(a(1) == [113, 114, 115])
    [G, vn] = old_(a);
else
    error('panelimport:r610', ['%s is not a Stata dataset of format ', ...
        '113-115 or 117-119'], f);
end
end

% ------------------------------------------------------------------------
function [G, vn] = new_(a)
rel = str2double(tag_(a, 'release'));
if ~any(rel == [117, 118, 119])
    error('panelimport:r610', 'Stata dataset format %d is not supported', rel);
end
le = strcmp(tag_(a, 'byteorder'), 'LSF');
p = pos_(a, '<K>') + 3;
if rel == 119
    K = num_(a(p:p + 3), 'uint32', le);
else
    K = num_(a(p:p + 1), 'uint16', le);
end
p = pos_(a, '<N>') + 3;
if rel == 117
    N = num_(a(p:p + 3), 'uint32', le);
else
    N = num_(a(p:p + 7), 'uint64', le);
end
p = pos_(a, '<map>') + 5;
map = zeros(1, 14);
for i = 1:14
    map(i) = num_(a(p + 8 * (i - 1):p + 8 * i - 1), 'uint64', le);
end
if rel == 117, nlen = 33; flen = 49; else, nlen = 129; flen = 57; end
p = map(3) + 1 + numel('<variable_types>');
typ = zeros(1, K);
for j = 1:K
    typ(j) = num_(a(p + 2 * (j - 1):p + 2 * j - 1), 'uint16', le);
end
p = map(4) + 1 + numel('<varnames>');
vn = cell(1, K);
for j = 1:K
    vn{j} = cstr_(a(p + nlen * (j - 1):p + nlen * j - 1), rel);
end
p = map(6) + 1 + numel('<formats>');
fmt = cell(1, K);
for j = 1:K
    fmt{j} = cstr_(a(p + flen * (j - 1):p + flen * j - 1), rel);
end
% widths of the variables in a record
w = zeros(1, K);
for j = 1:K
    t = typ(j);
    if t <= 2045
        w(j) = t;
    elseif t == 32768
        w(j) = 8;
    else
        wd = [8, 4, 4, 2, 1];
        w(j) = wd(t - 65525);
    end
end
% strL: the GSO table
gso = containers.Map('KeyType', 'char', 'ValueType', 'any');
if any(typ == 32768)
    q = map(11) + 1 + numel('<strls>');
    e = map(12) + 1;
    while q + 3 <= e && strcmp(char(a(q:q + 2)), 'GSO')
        v = num_(a(q + 3:q + 6), 'uint32', le);
        if rel == 117
            o = num_(a(q + 7:q + 10), 'uint32', le); q2 = q + 11;
        else
            o = num_(a(q + 7:q + 14), 'uint64', le); q2 = q + 15;
        end
        t = a(q2);
        len = num_(a(q2 + 1:q2 + 4), 'uint32', le);
        b = a(q2 + 5:q2 + 4 + len);
        if t == 130 && ~isempty(b) && b(end) == 0, b = b(1:end - 1); end
        gso(sprintf('%d_%d', v, o)) = text_(b, rel);
        q = q2 + 5 + len;
    end
end
p = map(10) + 1 + numel('<data>');
rl = sum(w);
D = reshape(a(p:p + rl * N - 1), rl, N)';
G = repmat({''}, N, K);
off = [0, cumsum(w)];
for j = 1:K
    B = D(:, off(j) + 1:off(j + 1));
    t = typ(j);
    if t <= 2045
        for i = 1:N
            G{i, j} = cstr_(B(i, :), rel);
        end
    elseif t == 32768
        for i = 1:N
            if rel == 117
                v = num_(B(i, 1:4), 'uint32', le);
                o = num_(B(i, 5:8), 'uint32', le);
            else
                v = num_(B(i, 1:2), 'uint16', le);
                o = num_([B(i, 3:8), 0, 0], 'uint64', le);
                if ~le, o = num_([0, 0, B(i, 3:8)], 'uint64', le); end
            end
            k = sprintf('%d_%d', v, o);
            if isKey(gso, k), G{i, j} = gso(k); end
        end
    else
        x = numcol_(B, t, le);
        G(:, j) = fmtcol_(x, fmt{j});
    end
end
end

% ------------------------------------------------------------------------
function [G, vn] = old_(a)
rel = a(1);
le = a(2) == 2;
K = num_(a(5:6), 'uint16', le);
N = num_(a(7:10), 'uint32', le);
p = 10 + 81 + 18 + 1;
typ = double(a(p:p + K - 1)); p = p + K;
vn = cell(1, K);
for j = 1:K
    vn{j} = cstr_(a(p:p + 32), 0); p = p + 33;
end
p = p + 2 * (K + 1);
if rel == 113, flen = 12; else, flen = 49; end
fmt = cell(1, K);
for j = 1:K
    fmt{j} = cstr_(a(p:p + flen - 1), 0); p = p + flen;
end
p = p + 33 * K + 81 * K;
% expansion fields
while true
    t = a(p);
    len = num_(a(p + 1:p + 4), 'uint32', le);
    p = p + 5;
    if t == 0 && len == 0, break; end
    p = p + len;
end
w = zeros(1, K);
for j = 1:K
    t = typ(j);
    if t <= 244
        w(j) = t;
    else
        wd = [1, 2, 4, 4, 8];
        w(j) = wd(t - 250);
    end
end
rl = sum(w);
D = reshape(a(p:p + rl * N - 1), rl, N)';
G = repmat({''}, N, K);
off = [0, cumsum(w)];
map = [65530, 65529, 65528, 65527, 65526];
for j = 1:K
    B = D(:, off(j) + 1:off(j + 1));
    if typ(j) <= 244
        for i = 1:N
            G{i, j} = cstr_(B(i, :), 0);
        end
    else
        x = numcol_(B, map(typ(j) - 250), le);
        G(:, j) = fmtcol_(x, fmt{j});
    end
end
end

% ------------------------------------------------------------------------
function x = numcol_(B, t, le)
switch t
    case 65526, cls = 'double'; lim = 8.988465674311579e+307;
    case 65527, cls = 'single'; lim = 1.7014117331926443e+38;
    case 65528, cls = 'int32';  lim = 2147483620;
    case 65529, cls = 'int16';  lim = 32740;
    otherwise,  cls = 'int8';   lim = 100;
end
B = B';
y = typecast(uint8(B(:)'), cls);
if le ~= little_()
    y = swapbytes(y);
end
x = double(y(:));
x(x > lim) = NaN;
end

function s = fmtcol_(x, fmt)
s = repmat({''}, numel(x), 1);
F = 0;
f = lower(fmt);
if ~isempty(regexp(f, '^%-?t[dc]', 'once'))
    if ~isempty(regexp(f, '^%-?tc', 'once')), F = -1; else, F = 365; end
elseif ~isempty(regexp(f, '^%-?tw', 'once')), F = 52;
elseif ~isempty(regexp(f, '^%-?tm', 'once')), F = 12;
elseif ~isempty(regexp(f, '^%-?tq', 'once')), F = 4;
elseif ~isempty(regexp(f, '^%-?th', 'once')), F = 2;
elseif ~isempty(regexp(f, '^%-?ty', 'once')), F = 1;
end
for i = 1:numel(x)
    if isnan(x(i)), continue; end
    if F == -1
        d = floor(x(i) / 86400000);
        r = x(i) - d * 86400000;
        s{i} = sprintf('%s %02d:%02d:%02d', xu_time_('fmt', d, 365), ...
            floor(r / 3600000), floor(mod(r, 3600000) / 60000), ...
            floor(mod(r, 60000) / 1000));
    elseif F
        s{i} = xu_time_('fmt', x(i), F);
    else
        s{i} = g21_(x(i));
    end
end
end

% Stata's %21.0g
function s = g21_(x)
if x == fix(x) && abs(x) < 1e21
    s = sprintf('%.0f', x);
    return
end
e = sprintf('%.18e', x);
E = str2double(e(find(e == 'e', 1) + 1:end));
s = '';
if E >= -5
    s = sprintf('%.*f', max(0, 18 - E), x);
    if any(s == '.')
        s = regexprep(s, '0+$', '');
        s = regexprep(s, '\.$', '');
    end
    s = regexprep(s, '^(-?)0\.', '$1.');
end
if isempty(s) || numel(s) > 21
    s = sprintf('%.14e', x);
end
end

function t = little_()
[~, ~, e] = computer;
t = e == 'L';
end

function x = num_(b, cls, le)
x = typecast(uint8(b), cls);
if le ~= little_()
    x = swapbytes(x);
end
x = double(x);
end

function s = tag_(a, name)
p = pos_(a, ['<', name, '>']) + numel(name) + 2;
q = pos_(a, ['</', name, '>']);
s = char(a(p:q - 1));
end

function p = pos_(a, t)
p = strfind(char(a(1:min(end, 100000))), t);
if isempty(p)
    p = strfind(char(a), t);
end
p = p(1);
end

function s = cstr_(b, rel)
k = find(b == 0, 1);
if ~isempty(k), b = b(1:k - 1); end
s = text_(b, rel);
end

function s = text_(b, rel)
if isempty(b)
    s = '';
elseif rel >= 118
    if xu_text_('octave')
        s = char(b);
    else
        s = native2unicode(uint8(b), 'UTF-8');
    end
else
    s = native2unicode(uint8(b), 'ISO-8859-1');
end
s = s(:)';
end
