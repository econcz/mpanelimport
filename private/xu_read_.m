function varargout = xu_read_(op, varargin)
% XU_READ_ The readers of panelimport (the file as a grid of strings):
%   k = xu_read_('kind', f)            'excel', 'markup' or 'text' (Stata's
%                                      _xu_kind(): the magic bytes, and an
%                                      HTML or XML file)
%   e = xu_read_('enc', f)             the encoding of delimited text:
%                                      utf-16le, utf-16be, utf-8 or latin1
%   d = xu_read_('delim', f, enc)      the delimiter: tab, ";", "|" or ","
%   [G, vn] = xu_read_('delimited', f, enc, dlm)   the grid of a delimited
%                                      file, as Stata's import delimited
%                                      with varnames(nonames),
%                                      stringcols(_all) and
%                                      bindquote(strict) (loose binding if
%                                      a quote is not closed)
%   s = xu_read_('sheets', f)          the names of the sheets of a
%                                      workbook
%   [G, vn] = xu_read_('excel', f, sheet, range)   the grid of a sheet,
%                                      as Stata's import excel, allstring
%   [G, vn] = xu_read_('dta', f)       the grid of a Stata dataset (the
%                                      variable names are vn)
switch op
    case 'kind'
        varargout{1} = kind_(varargin{1});
    case 'enc'
        varargout{1} = enc_(varargin{1});
    case 'delim'
        varargout{1} = delim_(varargin{1}, varargin{2});
    case 'delimited'
        [varargout{1:2}] = delimited_(varargin{:});
    case 'sheets'
        varargout{1} = sheets_(varargin{1});
    case 'excel'
        [varargout{1:2}] = excel_(varargin{:});
    case 'dta'
        [varargout{1:2}] = xu_dta_(varargin{1});
    otherwise
        error('panelimport:internal', 'unknown operation %s', op);
end
end

% ------------------------------------------------------------------------
% bytes, file type, encoding and delimiter
% ------------------------------------------------------------------------
function a = bytes_(f, n)
fid = fopen(f, 'r');
if fid < 0
    error('panelimport:r601', 'file %s not found', f);
end
c = onCleanup(@() fclose(fid));
if isinf(n)
    a = fread(fid, Inf, 'uint8=>double')';
else
    a = fread(fid, n, 'uint8=>double')';
end
if isempty(a), a = zeros(1, 0); end
end

function k = kind_(f)
a = bytes_(f, 512);
if numel(a) >= 4
    if isequal(a(1:4), [208, 207, 17, 224]), k = 'excel'; return; end
    if isequal(a(1:4), [80, 75, 3, 4]),      k = 'excel'; return; end
end
% HTML or XML, e.g. an error page saved under the name of a data file
for i = 1:numel(a)
    if any(a(i) == [0, 9, 10, 13, 32, 187, 191, 239, 254, 255]), continue; end
    if a(i) == 60, k = 'markup'; else, k = 'text'; end
    return
end
k = 'text';
end

function e = enc_(f)
a = bytes_(f, 8192);
n = numel(a);
if n >= 2
    if isequal(a(1:2), [255, 254]), e = 'utf-16le'; return; end
    if isequal(a(1:2), [254, 255]), e = 'utf-16be'; return; end
end
if n >= 3 && isequal(a(1:3), [239, 187, 191]), e = 'utf-8'; return; end
if n >= 4
    z1 = sum(a(2:2:n - mod(n, 2)) == 0);
    z2 = sum(a(1:2:n - 1) == 0);
    if z1 > n / 8 && z1 > 3 * z2, e = 'utf-16le'; return; end
    if z2 > n / 8 && z2 > 3 * z1, e = 'utf-16be'; return; end
end
% invalid UTF-8 means latin1; a character cut at the end of a sample of
% 8192 bytes is left out
k = n;
if n == 8192
    while k > 1 && a(k) >= 128 && a(k) < 192 && n - k < 3
        k = k - 1;
    end
    if a(k) >= 192, k = k - 1; end
end
if k && ~utf8ok_(a(1:k))
    e = 'latin1';
    return
end
e = 'utf-8';
end

function ok = utf8ok_(a)
ok = true;
if all(a < 128), return; end
i = 1; n = numel(a);
while i <= n
    b = a(i);
    if b < 128
        i = i + 1;
        continue
    end
    if b >= 194 && b <= 223
        m = 1; lo = 128; hi = 191;
    elseif b >= 224 && b <= 239
        m = 2; lo = 128; hi = 191;
        if b == 224, lo = 160; end
        if b == 237, hi = 159; end
    elseif b >= 240 && b <= 244
        m = 3; lo = 128; hi = 191;
        if b == 240, lo = 144; end
        if b == 244, hi = 143; end
    else
        ok = false; return
    end
    if i + m > n
        ok = false; return
    end
    if a(i + 1) < lo || a(i + 1) > hi || ...
            any(a(i + 2:i + m) < 128 | a(i + 2:i + m) > 191)
        ok = false; return
    end
    i = i + m + 1;
end
end

function s = decode_(a, enc)
switch lower(strrep(enc, '_', '-'))
    case {'utf-8', 'utf8'}
        cs = 'UTF-8';
    case {'utf-16le', 'utf16le'}
        cs = 'UTF-16LE';
        a = a(1:end - mod(numel(a), 2));
    case {'utf-16be', 'utf16be'}
        cs = 'UTF-16BE';
        a = a(1:end - mod(numel(a), 2));
    case {'utf-16', 'utf16'}
        cs = 'UTF-16LE';
        if numel(a) >= 2 && isequal(a(1:2), [254, 255]), cs = 'UTF-16BE'; end
        a = a(1:end - mod(numel(a), 2));
    case {'latin1', 'iso-8859-1', 'latin-1', 'iso8859-1'}
        cs = 'ISO-8859-1';
    otherwise
        cs = enc;
end
if isempty(a)
    s = '';
    return
end
if strcmp(cs, 'UTF-8') && xu_text_('octave')
    s = char(a);                      % Octave keeps text in UTF-8
else
    s = native2unicode(uint8(a), cs);
end
s = s(:)';
% the byte-order mark
bom = xu_text_('char', 65279);
if strncmp(s, bom, numel(bom))
    s = s(numel(bom) + 1:end);
end
end

function d = delim_(f, enc)
a = bytes_(f, 16384);
d = ',';
if isempty(a), return; end
if ~isempty(enc) && ~strcmp(enc, 'utf-8')
    b = decode_(a, enc);
else
    b = char(a);
    if ~xu_text_('octave'), b = decode_(a, 'utf-8'); end
end
b = regexprep(b, '"[^"]*"', '');
b = strrep(b, char(13), '');
L = regexp(b, '\n', 'split');
L = L(~cellfun('isempty', regexprep(L, '^ +| +$', '')));
if numel(L) > 50, L = L(1:50); end
if isempty(L), return; end
D = {char(9), ';', '|', ','};
best = 0; bj = 4;
% the delimiter whose most common (nonzero) count per line is shared by
% the most lines; ties: tab, semicolon, pipe, comma
for j = 1:4
    c = zeros(numel(L), 1);
    for i = 1:numel(L)
        p = find(L{i} == D{j});
        nd = numel(p);
        nt = nd + sum(diff([0, p, numel(L{i}) + 1]) > 1);
        if nt > 1, c(i) = nd; end
    end
    c = c(c > 0);
    if isempty(c), continue; end
    k = 0;
    for i = 1:numel(c)
        k = max(k, sum(c == c(i)));
    end
    if k > best
        best = k; bj = j;
    end
end
if bj == 1, d = 'tab'; else, d = D{bj}; end
end

% ------------------------------------------------------------------------
% delimited text
% ------------------------------------------------------------------------
function [G, vn] = delimited_(f, enc, dlm, varargin)
a = bytes_(f, Inf);
if isempty(enc), enc = enc_(f); end
s = decode_(a, enc);
if isempty(dlm), dlm = delim_(f, enc); end
if strcmpi(dlm, 'tab'), dlm = char(9); end
dlm = strrep(dlm, '\t', char(9));
% line ends: CR LF, LF or CR; line breaks within quoted cells are kept as
% in the file (CR LF or LF)
[G, ok] = parse_(s, dlm, true);
if ~ok
    G = parse_(s, dlm, false);
end
vn = arrayfun(@(j) sprintf('v%d', j), 1:size(G, 2), 'UniformOutput', false);
end

function [G, ok] = parse_(s, dlm, strict)
ok = true;
n = numel(s);
if n == 0
    G = cell(0, 0);
    return
end
if s(end) ~= char(10) && s(end) ~= char(13)
    s = [s, char(10)];
    n = n + 1;
end
isd = false(1, n);
for k = 1:numel(dlm)
    isd = isd | s == dlm(k);
end
% a line ends at LF or at a CR that is not followed by LF; the CR of a
% CR LF is left out of the line ends below
iscr = s == char(13);
nl = s == char(10) | (iscr & [s(2:end) ~= char(10), true]);
q = find(s == '"');
reg = zeros(1, n + 1);                % +1 at a start, -1 after an end
i = 1;
if ~strict
    nlp = find(nl);
end
while i <= numel(q)
    p = q(i);
    if p == 1 || isd(p - 1) || nl(p - 1)
        j = i + 1;
        while j < numel(q) && q(j + 1) == q(j) + 1
            j = j + 2;
        end
        if strict
            if j > numel(q)
                ok = false;
                G = {};
                return
            end
            e = q(j);
        else
            le = nlp(find(nlp > p, 1));
            if j > numel(q) || q(j) > le
                e = le - 1;           % not closed: up to the end of line
                j = find(q > e, 1);
                if isempty(j), j = numel(q) + 1; end
                j = j - 1;
            else
                e = q(j);
            end
        end
        reg(p) = reg(p) + 1;
        reg(e + 1) = reg(e + 1) - 1;
        i = j + 1;
    else
        i = i + 1;
    end
end
inr = cumsum(reg(1:n)) > 0;
sep = (isd | nl) & ~inr;
% the CR of a CR LF that ends a line (outside quotes)
crl = iscr & [s(2:end) == char(10) & sep(2:end), false];
e = find(sep);
b = [1, e(1:end - 1) + 1];
cnt = cumsum(double(crl));
len = e - b - (cnt(e) - [0, cnt(e(1:end - 1))]);
F = mat2cell(s(~sep & ~crl), 1, len);   % the fields without separators
isnl = nl(e);
row = cumsum([1, isnl(1:end - 1)]);
col = ones(size(row));
for k = 2:numel(row)
    if row(k) == row(k - 1)
        col(k) = col(k - 1) + 1;
    end
end
% quoted fields: the quotes removed, "" read as "
qf = find(strncmp(F, '"', 1));
for k = qf
    t = F{k};
    m = regexp(t, '^"((?:[^"]|"")*)"([\s\S]*)$', 'tokens', 'once');
    if isempty(m)
        t = t(2:end);
    else
        t = [m{1}, m{2}];
    end
    F{k} = strrep(t, '""', '"');
end
% empty lines are left out
nr = max(row);
cnt = accumarray(row(:), 1, [nr, 1]);
len = cellfun('length', F);
emp = accumarray(row(:), len(:), [nr, 1]) == 0 & cnt == 1 & ...
    accumarray(row(:), double(qf_mask_(numel(F), qf))', [nr, 1]) == 0;
keep = find(~emp);
newrow = zeros(nr, 1);
newrow(keep) = 1:numel(keep);
K = max([0, col(~emp(row))]);
G = repmat({''}, numel(keep), K);
sel = ~emp(row);
ri = newrow(row(sel));
ci = col(sel);
G(sub2ind(size(G), ri(:), ci(:))) = F(sel);
end

function m = qf_mask_(n, qf)
m = false(1, n);
m(qf) = true;
end

% ------------------------------------------------------------------------
% Excel
% ------------------------------------------------------------------------
function s = sheets_(f)
f0 = f;
[f, cln] = excelfile_(f); %#ok<ASGLU>
try
    if own_()
        rd = own_reader_(f);
        s = rd('sheets', f);
    else
        s = cellstr(sheetnames(f));
    end
catch e
    corrupt_(e, f0);
end
if isempty(s)
    error('panelimport:r601', 'no worksheets found');
end
s = s(:)';
end

% a workbook that cannot be read (a zip, index or reader error) is r(603)
function corrupt_(e, f)
if strncmp(e.identifier, 'panelimport:r', 13)
    rethrow(e);
end
error('panelimport:r603', '%s could not be read as an Excel workbook', f);
end

function t = own_()
% GNU Octave (and MATLAB without readcell) use the readers of panelimport
t = xu_text_('octave') || ~exist('readcell', 'file');
end

function rd = own_reader_(f)
a = bytes_(f, 4);
if numel(a) == 4 && isequal(a, [208, 207, 17, 224])
    rd = @xu_xls_;                    % Excel 97-2003 (BIFF8)
else
    rd = @xu_xlsx_;                   % Excel 2007+ (OOXML)
end
end

function [f, cln] = excelfile_(f)
% a copy with the extension of its format (MATLAB reads by extension)
cln = [];
a = bytes_(f, 4);
[~, ~, ext] = fileparts(f);
ext = lower(ext);
want = '';
if numel(a) == 4 && isequal(a, [80, 75, 3, 4]) && ~any(strcmp(ext, ...
        {'.xlsx', '.xlsm', '.xltx', '.xltm'}))
    want = '.xlsx';
elseif numel(a) == 4 && isequal(a, [208, 207, 17, 224]) && ~strcmp(ext, '.xls')
    want = '.xls';
end
if ~isempty(want)
    t = [tempname, want];
    copyfile(f, t);
    f = t;
    cln = onCleanup(@() delete(t));
end
end

function [G, vn] = excel_(f, sheet, rng)
f0 = f;
[f, cln] = excelfile_(f); %#ok<ASGLU>
if own_()
    try
        rd = own_reader_(f);
        [G, c0] = rd('read', f, sheet, rng);
    catch e
        corrupt_(e, f0);
    end
    vn = arrayfun(@(j) letter_(c0 + j - 1), 1:size(G, 2), ...
        'UniformOutput', false);
    return
end
args = {};
if ~isempty(sheet)
    % a worksheet that does not exist is r(601)
    s = sheets_(f);
    if ischar(sheet) && ~any(strcmp(s, sheet)) || isnumeric(sheet) && ...
            (sheet < 1 || sheet > numel(s) || sheet ~= fix(sheet))
        if ischar(sheet)
            error('panelimport:r601', 'worksheet %s not found', sheet);
        end
        error('panelimport:r601', 'worksheet %d not found', sheet);
    end
    args = {'Sheet', sheet};
end
try
    if isempty(rng)
        C = readcell(f, args{:}, 'Range', 'A1');
    else
        C = readcell(f, args{:}, 'Range', rng);
    end
catch e
    corrupt_(e, f0);
end
if isempty(rng)
    r0 = 1; c0 = 1;
else
    [r0, c0, r1, c1] = range_(rng);
    if ~isnan(r1)
        D = cell(r1 - r0 + 1, c1 - c0 + 1);
        D(1:min(end, size(C, 1)), 1:min(end, size(C, 2))) = ...
            C(1:min(end, size(D, 1)), 1:min(end, size(D, 2)));
        C = D;
    end
end
G = repmat({''}, size(C));
for i = 1:numel(C)
    G{i} = cell2str_(C{i});
end
if isempty(rng) && ~isempty(G)
    % Stata reads the used range: leading empty rows and columns are out
    nz = ~cellfun('isempty', G);
    fr = find(any(nz, 2), 1);
    fc = find(any(nz, 1), 1);
    if isempty(fr)
        G = cell(0, 0);
    else
        G = G(fr:end, fc:end);
        r0 = r0 + fr - 1; %#ok<NASGU>
        c0 = c0 + fc - 1;
    end
end
vn = arrayfun(@(j) letter_(c0 + j - 1), 1:size(G, 2), 'UniformOutput', false);
end

function [r0, c0, r1, c1] = range_(rng)
t = regexp(upper(rng), '^([A-Z]+)(\d+)(?::([A-Z]+)(\d+))?$', 'tokens', 'once');
r1 = NaN; c1 = NaN;
if isempty(t)
    r0 = 1; c0 = 1;
    return
end
c0 = col_(t{1}); r0 = str2double(t{2});
if numel(t) >= 4 && ~isempty(t{3})
    c1 = col_(t{3}); r1 = str2double(t{4});
end
end

function c = col_(l)
c = 0;
for i = 1:numel(l)
    c = c * 26 + double(l(i)) - 64;
end
end

function l = letter_(c)
l = '';
n = c;
while n > 0
    l = [char(65 + mod(n - 1, 26)), l]; %#ok<AGROW>
    n = floor((n - 1) / 26);
end
end

function s = cell2str_(v)
if ischar(v)
    s = v;
elseif isa(v, 'string')
    if ismissing(v), s = ''; else, s = char(v); end
elseif isa(v, 'datetime')
    if isnat(v)
        s = '';
        return
    end
    M = {'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', ...
        'oct', 'nov', 'dec'};
    [y, m, d] = ymd(v);
    [hh, mm, ss] = hms(v);
    s = sprintf('%02d%s%04d', d, M{m}, y);
    if hh || mm || ss
        s = sprintf('%s %02d:%02d:%02d', s, hh, mm, round(ss));
    end
elseif islogical(v)
    if v, s = 'TRUE'; else, s = 'FALSE'; end
elseif isnumeric(v)
    if isempty(v) || isnan(v)
        s = '';
    else
        s = xu_xlnum_(double(v));
    end
elseif isa(v, 'missing')
    s = '';
elseif isa(v, 'duration')
    s = char(v);
else
    s = '';
end
end
