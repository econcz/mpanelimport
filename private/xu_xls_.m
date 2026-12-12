function varargout = xu_xls_(op, f, varargin)
% XU_XLS_ A reader of binary Excel workbooks (.xls, BIFF8: Excel 97 to
%   2003) in base MATLAB/GNU Octave, used where readcell is not available
%   (GNU Octave):
%   s = xu_xls_('sheets', f)                  the names of the worksheets
%   [G, c0] = xu_xls_('read', f, sheet, rng)  the cells of a worksheet (a
%       name or a number) as strings, as xu_xlsx_ returns them.
%   The workbook stream is read from the compound file (FAT and mini FAT);
%   the cells are read from the records LABELSST, LABEL, RSTRING, NUMBER,
%   RK, MULRK, FORMULA (with STRING) and BOOLERR, the shared strings from
%   SST (with CONTINUE), and the date formats from XF and FORMAT.
fid = fopen(f, 'r');
a = fread(fid, Inf, 'uint8=>uint8')';
fclose(fid);
w = stream_(a, f);
[sh, sst, isdate, d1904] = globals_(w);
switch op
    case 'sheets'
        varargout{1} = {sh.name};
    case 'read'
        sheet = varargin{1};
        rng = '';
        if numel(varargin) >= 2, rng = varargin{2}; end
        if isempty(sheet)
            k = 1;
        elseif isnumeric(sheet)
            k = sheet;
        else
            k = find(strcmp({sh.name}, sheet), 1);
            if isempty(k)
                error('panelimport:r601', 'worksheet %s not found', sheet);
            end
        end
        if k < 1 || k > numel(sh)
            error('panelimport:r601', 'worksheet %d not found', k);
        end
        [varargout{1:2}] = cells_(w, sh(k).pos, sst, isdate, d1904, rng);
end
end

% ------------------------------------------------------------------------
% the compound file
% ------------------------------------------------------------------------
function w = stream_(a, f)
if numel(a) < 512 || ~isequal(a(1:8), uint8([208 207 17 224 161 177 26 225]))
    error('panelimport:r603', '%s is not an Excel 97-2003 workbook', f);
end
ss = 2 ^ u16_(a, 31);                  % sector size
mss = 2 ^ u16_(a, 33);                 % mini sector size
nfat = u32_(a, 45);
dir1 = u32_(a, 49);
cutoff = u32_(a, 57);
mfat1 = u32_(a, 61);
difat1 = u32_(a, 69);
ndifat = u32_(a, 73);
sec = @(n) double(n + 1) * ss;         % offset (0-based) of sector n
% the sectors of the FAT: the header DIFAT, then the DIFAT chain
fs = zeros(1, 0);
for i = 0:108
    v = u32_(a, 77 + 4 * i);
    if v < 4294967292, fs(end + 1) = v; end %#ok<AGROW>
end
d = difat1;
for k = 1:ndifat
    if d >= 4294967292, break; end
    o = sec(d);
    for i = 0:ss / 4 - 2
        v = u32_(a, o + 1 + 4 * i);
        if v < 4294967292, fs(end + 1) = v; end %#ok<AGROW>
    end
    d = u32_(a, o + 1 + ss - 4);
end
fs = fs(1:min(end, nfat));
fat = zeros(1, numel(fs) * ss / 4);
for k = 1:numel(fs)
    o = sec(fs(k));
    fat((k - 1) * ss / 4 + 1:k * ss / 4) = double(typecast(a(o + 1:o + ss), ...
        'uint32'));
end
chain = @(s0) chain_(fat, s0);
rd = @(s0, n) read_(a, chain(s0), ss, n, sec);
% the directory
ds = chain(dir1);
dirb = zeros(1, 0, 'uint8');
for k = ds
    o = sec(k);
    dirb = [dirb, a(o + 1:o + ss)]; %#ok<AGROW>
end
ne = numel(dirb) / 128;
root = []; wb = [];
for i = 0:ne - 1
    e = dirb(i * 128 + 1:(i + 1) * 128);
    nl = double(typecast(e(65:66), 'uint16'));
    if nl < 2, continue; end
    nm = char(typecast(e(1:nl - 2), 'uint16'));
    t = e(67);
    st = double(typecast(e(117:120), 'uint32'));
    sz = double(typecast(e(121:124), 'uint32'));
    if t == 5
        root = [st, sz];
    elseif t == 2 && any(strcmpi(nm, {'Workbook', 'Book'})) && isempty(wb)
        wb = [st, sz];
    end
end
if isempty(wb)
    error('panelimport:r603', '%s has no workbook stream', f);
end
if wb(2) >= cutoff
    w = rd(wb(1), wb(2));
else
    % the mini stream
    ms = rd(root(1), root(2));
    mf = chain(mfat1);
    mfat = zeros(1, 0);
    for k = mf
        o = sec(k);
        mfat = [mfat, double(typecast(a(o + 1:o + ss), 'uint32'))]; %#ok<AGROW>
    end
    c = chain_(mfat, wb(1));
    w = zeros(1, 0, 'uint8');
    for k = c
        w = [w, ms(k * mss + 1:(k + 1) * mss)]; %#ok<AGROW>
    end
    w = w(1:wb(2));
end
end

function c = chain_(fat, s0)
c = zeros(1, 0);
s = s0;
while s < 4294967292 && numel(c) <= numel(fat)
    c(end + 1) = s; %#ok<AGROW>
    s = fat(s + 1);
end
end

function b = read_(a, c, ss, n, sec)
b = zeros(1, numel(c) * ss, 'uint8');
for k = 1:numel(c)
    o = sec(c(k));
    b((k - 1) * ss + 1:k * ss) = a(o + 1:o + ss);
end
b = b(1:min(n, end));
end

function v = u16_(a, p)
v = double(typecast(a(p:p + 1), 'uint16'));
end

function v = u32_(a, p)
v = double(typecast(a(p:p + 3), 'uint32'));
end

% ------------------------------------------------------------------------
% the workbook globals: sheets, shared strings, formats
% ------------------------------------------------------------------------
function [sh, sst, isdate, d1904] = globals_(w)
sh = struct('name', {}, 'pos', {});
sst = {};
fmts = containers.Map('KeyType', 'double', 'ValueType', 'any');
xf = zeros(1, 0);
d1904 = false;
p = 1;
n = numel(w);
while p + 3 <= n
    id = u16_(w, p);
    len = u16_(w, p + 2);
    r = w(p + 4:p + 3 + len);
    p = p + 4 + len;
    switch id
        case 133                                   % BOUNDSHEET
            if r(6) == 0
                sh(end + 1).name = xlstr_(r, 7, 1); %#ok<AGROW>
                sh(end).pos = double(typecast(r(1:4), 'uint32'));
            end
        case 252                                   % SST (with CONTINUE)
            segs = {r};
            while p + 3 <= n && u16_(w, p) == 60
                len = u16_(w, p + 2);
                segs{end + 1} = w(p + 4:p + 3 + len); %#ok<AGROW>
                p = p + 4 + len;
            end
            sst = sst_(segs);
        case 1054                                  % FORMAT
            fmts(u16_(r, 1)) = xlstr_(r, 3, 2);
        case 224                                   % XF
            xf(end + 1) = u16_(r, 3); %#ok<AGROW>
        case 34                                    % DATEMODE
            d1904 = u16_(r, 1) == 1;
        case 10                                    % EOF of the globals
            break
    end
end
isdate = false(1, numel(xf));
for i = 1:numel(xf)
    id = xf(i);
    if (id >= 14 && id <= 22) || (id >= 27 && id <= 36) || ...
            (id >= 45 && id <= 47) || (id >= 50 && id <= 58)
        isdate(i) = true;
    elseif isKey(fmts, id)
        c = regexprep(fmts(id), '"[^"]*"|\[[^\]]*\]|\\.|_.|\*.', '');
        isdate(i) = ~isempty(regexp(lower(c), '[dmyhs]', 'once')) && ...
            ~strcmpi(c, 'general');
    end
end
end

% a string with a length of n bytes (1 or 2) at position p
function s = xlstr_(r, p, n)
if n == 1
    cch = double(r(p));
else
    cch = u16_(r, p);
end
fl = r(p + n);
q = p + n + 1;
if bitand(fl, 1)
    s = dec16_(r(q:q + 2 * cch - 1));
else
    s = dec8_(r(q:q + cch - 1));
end
end

function s = dec8_(b)
if isempty(b)
    s = '';
elseif all(b < 128) || ~xu_text_('octave')
    s = char(double(b));
else
    s = native2unicode(uint8(b), 'ISO-8859-1');
end
s = s(:)';
end

function s = dec16_(b)
if isempty(b)
    s = '';
    return
end
u = double(typecast(uint8(b), 'uint16'));
if ~xu_text_('octave') || all(u < 128)
    s = char(u);
else
    s = native2unicode(uint8(b), 'UTF-16LE');
end
s = s(:)';
end

% the shared strings: XLUnicodeRichExtendedString, split by CONTINUE
function s = sst_(segs)
r = segs{1};
nu = double(typecast(r(5:8), 'uint32'));
s = cell(1, nu);
k = 1; p = 9;                              % segment and position
for i = 1:nu
    if p > numel(segs{k}) && k < numel(segs)
        k = k + 1; p = 1;
    end
    r = segs{k};
    cch = u16_(r, p);
    fl = r(p + 2);
    p = p + 3;
    nrun = 0; next = 0;
    if bitand(fl, 8)
        nrun = u16_(r, p); p = p + 2;
    end
    if bitand(fl, 4)
        next = u32_(r, p); p = p + 4;
    end
    hi = bitand(fl, 1);
    t = '';
    left = cch;
    while left > 0
        if p > numel(r)
            k = k + 1; r = segs{k};
            hi = bitand(r(1), 1);              % a new flag byte
            p = 2;
        end
        if hi
            m = min(left, floor((numel(r) - p + 1) / 2));
            t = [t, dec16_(r(p:p + 2 * m - 1))]; %#ok<AGROW>
            p = p + 2 * m;
        else
            m = min(left, numel(r) - p + 1);
            t = [t, dec8_(r(p:p + m - 1))]; %#ok<AGROW>
            p = p + m;
        end
        left = left - m;
    end
    % the formatting runs and the extended data, possibly continued
    skip = 4 * nrun + next;
    while skip > 0
        if p > numel(r)
            k = k + 1; r = segs{k}; p = 1;
        end
        m = min(skip, numel(r) - p + 1);
        p = p + m;
        skip = skip - m;
    end
    s{i} = t;
end
end

% ------------------------------------------------------------------------
% the cells of a sheet
% ------------------------------------------------------------------------
function [G, c0] = cells_(w, pos, sst, isdate, d1904, rng)
n = numel(w);
p = pos + 1;
R = zeros(1, 0); C = R; V = {};
last = 0;                                   % a FORMULA waiting for STRING
while p + 3 <= n
    id = u16_(w, p);
    len = u16_(w, p + 2);
    r = w(p + 4:p + 3 + len);
    p = p + 4 + len;
    switch id
        case 10                                    % EOF
            break
        case 253                                   % LABELSST
            k = u32_(r, 7) + 1;
            if k <= numel(sst), v = sst{k}; else, v = ''; end
            [R, C, V] = add_(R, C, V, r, v);
        case {516, 214}                            % LABEL, RSTRING
            [R, C, V] = add_(R, C, V, r, xlstr_(r, 7, 2));
        case 515                                   % NUMBER
            x = typecast(r(7:14), 'double');
            [R, C, V] = add_(R, C, V, r, num_(x, xfd_(r, isdate), d1904));
        case 638                                   % RK
            x = rk_(r(7:10));
            [R, C, V] = add_(R, C, V, r, num_(x, xfd_(r, isdate), d1904));
        case 189                                   % MULRK
            row = u16_(r, 1);
            c1 = u16_(r, 3);
            m = (numel(r) - 6) / 6;
            for j = 0:m - 1
                q = 5 + 6 * j;
                ix = u16_(r, q) + 1;
                dt = ix <= numel(isdate) && isdate(ix);
                R(end + 1) = row + 1; C(end + 1) = c1 + j + 1; %#ok<AGROW>
                V{end + 1} = num_(rk_(r(q + 2:q + 5)), dt, d1904); %#ok<AGROW>
            end
        case 6                                     % FORMULA
            if r(13) == 255 && r(14) == 255
                switch r(7)
                    case 0                         % a string follows
                        [R, C, V] = add_(R, C, V, r, '');
                        last = numel(V);
                    case 1
                        if r(9), v = 'TRUE'; else, v = 'FALSE'; end
                        [R, C, V] = add_(R, C, V, r, v);
                end
            else
                x = typecast(r(7:14), 'double');
                [R, C, V] = add_(R, C, V, r, num_(x, xfd_(r, isdate), d1904));
            end
        case 519                                   % STRING
            if last
                V{last} = xlstr_(r, 1, 2);
                last = 0;
            end
        case 517                                   % BOOLERR
            if r(8) == 0
                if r(7), v = 'TRUE'; else, v = 'FALSE'; end
                [R, C, V] = add_(R, C, V, r, v);
            end
    end
end
keep = ~cellfun('isempty', V);
R = R(keep); C = C(keep); V = V(keep);
if ~isempty(rng)
    t = regexp(upper(rng), '^([A-Z]+)(\d+)(?::([A-Z]+)(\d+))?$', 'tokens', ...
        'once');
    c0 = col_(t{1}); r0 = str2double(t{2});
    if numel(t) >= 4 && ~isempty(t{3})
        c1 = col_(t{3}); r1 = str2double(t{4});
    else
        c1 = max([C, c0]); r1 = max([R, r0]);
    end
elseif isempty(V)
    G = cell(0, 0); c0 = 1;
    return
else
    r0 = min(R); c0 = min(C); r1 = max(R); c1 = max(C);
end
G = repmat({''}, r1 - r0 + 1, c1 - c0 + 1);
in = R >= r0 & R <= r1 & C >= c0 & C <= c1;
G(sub2ind(size(G), R(in) - r0 + 1, C(in) - c0 + 1)) = V(in);
end

function [R, C, V] = add_(R, C, V, r, v)
R(end + 1) = u16_(r, 1) + 1;
C(end + 1) = u16_(r, 3) + 1;
V{end + 1} = v;
end

function d = xfd_(r, isdate)
ix = u16_(r, 5) + 1;
d = ix <= numel(isdate) && isdate(ix);
end

function x = rk_(b)
v = typecast(uint8(b), 'uint32');
if bitand(v, 2)
    x = double(typecast(v, 'int32'));
    x = floor(x / 4);                        % the arithmetic shift by 2
else
    hi = bitand(v, uint32(4294967292));
    x = typecast([uint32(0), hi], 'double');
    if ~little_()
        x = typecast([hi, uint32(0)], 'double');
    end
end
if bitand(v, 1)
    x = x / 100;
end
end

function t = little_()
[~, ~, e] = computer;
t = e == 'L';
end

function s = num_(x, isd, d1904)
x = double(x);
if isnan(x) || isinf(x)
    s = '';
elseif isd
    s = date_(x, d1904);
else
    s = xu_xlnum_(x);
end
end

function s = date_(x, d1904)
if d1904
    t = datenum(1904, 1, 1) + x;
elseif x < 61
    t = datenum(1899, 12, 31) + x - 1;
else
    t = datenum(1899, 12, 30) + x;
end
v = datevec(floor(t));
M = {'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', ...
    'oct', 'nov', 'dec'};
s = sprintf('%02d%s%04d', v(3), M{v(2)}, v(1));
sec = round((t - floor(t)) * 86400);
if sec
    s = sprintf('%s %02d:%02d:%02d', s, floor(sec / 3600), ...
        floor(mod(sec, 3600) / 60), mod(sec, 60));
end
end

function c = col_(l)
c = 0;
for i = 1:numel(l)
    c = c * 26 + double(l(i)) - 64;
end
end
