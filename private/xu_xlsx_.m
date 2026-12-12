function varargout = xu_xlsx_(op, f, varargin)
% XU_XLSX_ A reader of Excel 2007+ workbooks (.xlsx, .xlsm) in base
%   MATLAB/GNU Octave (unzip and the XML of the sheets), used where
%   readcell is not available (GNU Octave):
%   s = xu_xlsx_('sheets', f)                  the names of the sheets
%   [G, c0] = xu_xlsx_('read', f, sheet, rng)  the cells of a sheet (a
%       name or a number) as strings, as Stata's import excel, allstring:
%       numbers with 16 significant digits (xu_xlnum_), dates as
%       01jan2020 (with the time if there is one), booleans TRUE/FALSE;
%       without rng the used range (from the first row and column with a
%       value), with rng (e.g. 'A3:D5') that range; c0 is the number of
%       the first column (1 for A).
d = tempname;
mkdir(d);
cln = onCleanup(@() rmdir(d, 's'));
try
    unzip(f, d);
catch
    error('panelimport:r603', '%s could not be read as an Excel workbook', f);
end
[names, targets, d1904] = book_(d);
switch op
    case 'sheets'
        varargout{1} = names;
    case 'read'
        sheet = varargin{1};
        rng = '';
        if numel(varargin) >= 2, rng = varargin{2}; end
        if isempty(sheet)
            k = 1;
        elseif isnumeric(sheet)
            k = sheet;
        else
            k = find(strcmp(names, sheet), 1);
            if isempty(k)
                error('panelimport:r601', 'worksheet %s not found', sheet);
            end
        end
        if k < 1 || k > numel(names)
            error('panelimport:r601', 'worksheet %d not found', k);
        end
        [varargout{1:2}] = sheet_(d, targets{k}, rng, d1904);
end
end

function t = read_(p)
if ~exist(p, 'file')
    t = '';
    return
end
fid = fopen(p, 'r');
b = fread(fid, Inf, 'uint8=>uint8')';
fclose(fid);
if xu_text_('octave')
    t = char(b);
else
    t = native2unicode(b, 'UTF-8');
end
end

function [names, targets, d1904] = book_(d)
w = read_(fullfile(d, 'xl', 'workbook.xml'));
r = read_(fullfile(d, 'xl', '_rels', 'workbook.xml.rels'));
d1904 = ~isempty(regexp(w, 'date1904="(1|true)"', 'once'));
sh = regexp(w, '<(?:\w+:)?sheet\s([^>]*)/?>', 'tokens');
names = cell(1, numel(sh));
targets = cell(1, numel(sh));
for i = 1:numel(sh)
    a = sh{i}{1};
    names{i} = unesc_(attr_(a, 'name'));
    id = attr_(a, 'r:id');
    if isempty(id), id = attr_(a, 'id'); end
    t = regexp(r, ['<Relationship\s[^>]*Id="', id, '"[^>]*>'], 'match', 'once');
    tg = attr_(t, 'Target');
    if strncmp(tg, '/', 1)
        tg = tg(2:end);
    else
        tg = ['xl/', tg];
    end
    targets{i} = tg;
end
end

function v = attr_(a, n)
v = regexp(a, ['(?:^|\s)', n, '="([^"]*)"'], 'tokens', 'once');
if isempty(v), v = ''; else, v = v{1}; end
end

function [G, c0] = sheet_(d, target, rng, d1904)
x = read_(fullfile(d, strrep(target, '/', filesep)));
ss = strings_(read_(fullfile(d, 'xl', 'sharedStrings.xml')));
isdate = styles_(read_(fullfile(d, 'xl', 'styles.xml')));
c = regexp(x, '<c\s([^>]*?)(?:/>|>([\s\S]*?)</c>)', 'tokens');
n = numel(c);
R = zeros(n, 1); C = zeros(n, 1); V = cell(n, 1);
r = 0; col = 0;
for i = 1:n
    a = c{i}{1};
    if numel(c{i}) > 1, body = c{i}{2}; else, body = ''; end
    ref = attr_(a, 'r');
    if ~isempty(ref)
        t = regexp(ref, '^([A-Z]+)(\d+)$', 'tokens', 'once');
        col = col_(t{1});
        r = str2double(t{2});
    else
        col = col + 1;
    end
    R(i) = r; C(i) = col;
    ty = attr_(a, 't');
    st = str2double(attr_(a, 's'));
    v = regexp(body, '<v>([\s\S]*?)</v>', 'tokens', 'once');
    if isempty(v), v = ''; else, v = v{1}; end
    switch ty
        case 's'
            k = str2double(v) + 1;
            if k >= 1 && k <= numel(ss), s = ss{k}; else, s = ''; end
        case 'inlineStr'
            s = text_(body);
        case 'str'
            s = unesc_(v);
        case 'e'
            s = '';                     % an error such as #N/A
        case 'b'
            if strcmp(v, '1'), s = 'TRUE'; else, s = 'FALSE'; end
        otherwise
            if isempty(v)
                s = '';
            else
                num = str2double(v);
                if ~isnan(st) && st + 1 <= numel(isdate) && isdate(st + 1)
                    s = date_(num, d1904);
                else
                    s = xu_xlnum_(num);
                end
            end
    end
    V{i} = s;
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
        c1 = max([C; c0]); r1 = max([R; r0]);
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

function s = strings_(x)
s = {};
if isempty(x), return; end
si = regexp(x, '<si>([\s\S]*?)</si>|<si/>', 'tokens');
s = cell(1, numel(si));
for i = 1:numel(si)
    if isempty(si{i}), s{i} = ''; else, s{i} = text_(si{i}{1}); end
end
end

function s = text_(b)
b = regexprep(b, '<rPh[\s\S]*?</rPh>', '');
t = regexp(b, '<t(?:\s[^>]*)?>([\s\S]*?)</t>', 'tokens');
s = '';
for i = 1:numel(t)
    s = [s, t{i}{1}]; %#ok<AGROW>
end
s = unesc_(s);
end

function s = unesc_(s)
if isempty(s), return; end
% _xHHHH_ escapes of OOXML
[tk, sp] = regexp(s, '_x([0-9A-Fa-f]{4})_', 'tokens', 'split');
if ~isempty(tk)
    out = sp{1};
    for i = 1:numel(tk)
        out = [out, xu_text_('char', hex2dec(tk{i}{1})), sp{i + 1}]; %#ok<AGROW>
    end
    s = out;
end
[tk, sp] = regexp(s, '&(#x[0-9A-Fa-f]+|#\d+|lt|gt|amp|quot|apos);', ...
    'tokens', 'split');
if isempty(tk), return; end
out = sp{1};
for i = 1:numel(tk)
    e = tk{i}{1};
    switch e
        case 'lt',   c = '<';
        case 'gt',   c = '>';
        case 'amp',  c = '&';
        case 'quot', c = '"';
        case 'apos', c = '''';
        otherwise
            if e(2) == 'x'
                c = xu_text_('char', hex2dec(e(3:end)));
            else
                c = xu_text_('char', str2double(e(2:end)));
            end
    end
    out = [out, c, sp{i + 1}]; %#ok<AGROW>
end
s = out;
end

% the cell styles (xf) whose number format is a date or time
function isdate = styles_(x)
isdate = false(1, 0);
if isempty(x), return; end
fm = regexp(x, '<numFmt\s([^>]*)/?>', 'tokens');
ids = zeros(1, numel(fm)); codes = cell(1, numel(fm));
for i = 1:numel(fm)
    ids(i) = str2double(attr_(fm{i}{1}, 'numFmtId'));
    codes{i} = unesc_(attr_(fm{i}{1}, 'formatCode'));
end
xf = regexp(x, '<cellXfs[^>]*>([\s\S]*?)</cellXfs>', 'tokens', 'once');
if isempty(xf), return; end
xs = regexp(xf{1}, '<xf\s([^>]*)/?>', 'tokens');
isdate = false(1, numel(xs));
for i = 1:numel(xs)
    id = str2double(attr_(xs{i}{1}, 'numFmtId'));
    if (id >= 14 && id <= 22) || (id >= 27 && id <= 36) || ...
            (id >= 45 && id <= 47) || (id >= 50 && id <= 58)
        isdate(i) = true;
    else
        k = find(ids == id, 1);
        if ~isempty(k)
            c = regexprep(codes{k}, '"[^"]*"|\[[^\]]*\]|\\.|_.|\*.', '');
            isdate(i) = ~isempty(regexp(lower(c), '[dmyhs]', 'once')) && ...
                isempty(regexp(lower(c), '^general$', 'once'));
        end
    end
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
