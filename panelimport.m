function [T, info] = panelimport(file, varargin)
%PANELIMPORT Import time series and panel data from non-trivial files.
%   [T, INFO] = PANELIMPORT(FILE) reads FILE (an Excel workbook, delimited
%   text such as CSV, TSV or the tab-delimited .xls exports of the IMF
%   World Economic Outlook, or a Stata dataset) as a grid of strings,
%   finds the header with the time periods (a "wide" table) or the time
%   column (a "long" table), the identifiers, the data rows and the
%   values, and returns a panel: one row per unit and period, with the
%   identifiers (a single one is named unit), a time variable named year,
%   halfyear, quarter, month, week or date, and one or more value
%   variables, sorted by the units and the time variable.
%   It is the MATLAB and GNU Octave version of the Stata command
%   xtimportu 2.0.2.
%
%   T is a table in MATLAB (the variable labels, i.e. the original header
%   text, in T.Properties.VariableDescriptions) and a scalar struct of
%   column vectors in GNU Octave (or in MATLAB with 'Output', 'struct').
%   INFO is a struct with Stata's stored results: N, N_g, T, header,
%   nonnumeric, duplicates (numbers); first, last, freq, layout, varlist,
%   timevar, panelvar, keep, encoding, delimiter (text, as r() of
%   xtimportu); plus variables, labels and notes (cell arrays).
%
%   The time variable: years are whole numbers (doubles); other
%   frequencies are datetime values in MATLAB (the first day of the
%   period, or the day) and datenum values in Octave; with 'tstring',
%   true, the labels 2020, 2020-H1, 2020-Q1, 2020-M1, 2020-W5 and
%   2020-01-31. Stata's week w of year y starts on 1 Jan + 7(w - 1).
%   Identifiers are numbers when all of them are numbers without leading
%   zeros, else text (cell arrays of char).
%
%   Name-value options (names are not case-sensitive):
%   Reading the file
%     'type'        'excel', 'delimited' or 'dta' (default: from the
%                   extension: .xls, .xlsx, .xlsm excel; .dta dta; else
%                   delimited); a "workbook" that is text is read as
%                   delimited text, and an HTML or XML file is an error
%     'sheet'       the sheet of a workbook (default: the first sheet with
%                   periods and values)
%     'cellrange'   first cell, last cell or both: 'A3', ':D5', 'A3:D5'.
%                   Addresses are absolute. An omitted start means the
%                   first used row and column. The header counts from the
%                   first row read. Reversed ranges or cells outside the
%                   used area give r(198).
%     'encoding'    encoding of delimited text (default: detected: UTF-8,
%                   UTF-16LE/BE with or without a byte-order mark, latin1)
%     'delimiter'   delimiter of delimited text, e.g. ',', ';', '|' or
%                   'tab' (default: detected)
%     'preformat'   a function of the grid of strings (a cell array) that
%                   returns the grid, applied before it is parsed
%     'postformat'  a function of the result T that returns T
%   Layout
%     'panel'       columns that identify the units (default: the shortest
%                   set of varying identifier columns, from the left, that
%                   identifies the rows)
%     'keep'        other identifier columns kept as variables
%     'series'      a column whose values name the series (one variable
%                   per series), e.g. the WEO Subject Code
%     'labels'      columns whose values label the variables of 'series'
%     'regex'       keeps the rows whose identifiers match a regular
%                   expression
%     'encode'      replaces the identifiers matched by the alternatives
%                   of 'regex' with these names ('Czechia|Slovakia')
%     'timevar'     the time column of a long table
%     'tformat'     a mask for the periods, e.g. 'YQ' or 'DMY'
%     'tfrequency'  'Y', 'H', 'Q', 'M', 'W' or 'D' (default: the most
%                   frequent one)
%     'tstring'     true: the periods as text labels
%   Values
%     'generate'    the name of the value variable (default 'value'; with
%                   'series' or several value columns, a prefix)
%     'float'       true: values rounded to single precision (stored as
%                   single)
%     'ignore'      characters removed from the values
%     'percent'     true: values divided by 100
%     'dpcomma'     true: decimal commas (also detected without it)
%     'missing'     further codes of missing values
%     'noempty'     true: rows without any value dropped
%     'aggregate'   'mean', 'sum', 'first', 'last', 'min' or 'max':
%                   repeated rows of a unit and period of a long table
%                   combined (default: the first one is kept)
%     'tostring'    true: values kept as text
%   Result
%     'quiet'       true: no notes and no summary line
%     'output'      'table' (MATLAB default) or 'struct' (Octave default)
%
%   Columns ('panel', 'keep', 'series', 'labels', 'timevar') are given as
%   one text of names separated by blanks or as a cell array or string
%   array: the names panelimport makes from the header (lower case,
%   without spaces, e.g. weosubjectcode), the original header text, Excel
%   letters (A, B, ...) or v1, v2, ... (the position in the file).
%
%   Errors carry the identifier panelimport:r<rc> and Stata's message,
%   which ends with " (r(<rc>))", where rc is the return code of
%   xtimportu, e.g. panelimport:r459 for "no time periods found in the
%   header or in a column (r(459))". A file that does not exist and a
%   worksheet that does not exist are r(601), a workbook that cannot be
%   read r(603), an HTML or XML file r(610), option errors r(198), a
%   column that is not found r(111), no periods r(459) and no data r(2000).
%
%   Long tables: the header is the row above the first period of any
%   frequency, or the row above it that holds the name given in
%   'timevar'. There is no row limit for named headers. Among rows with
%   at least two nonempty cells, use the last matching row before any
%   period appears and its leftmost match. A name found only in the
%   data gives r(111). A time column with
%   no periods gives r(459). For years, half years, quarters or months,
%   a reported value takes precedence over converted days for the same
%   unit and period before aggregation. Weeks cannot be converted to
%   those frequencies, nor days to weeks (r(459)). Quoted text preserves
%   CR, LF and CR LF within a field. Variable labels
%   are kept whole (Stata cuts them at 80 characters).
%
%   Examples (MATLAB and GNU Octave; see README.md for output):
%     E = fullfile(fileparts(which('panelimport')), 'examples');
%     T = panelimport(fullfile(E, 'grunfeld.xlsx'), 'generate', ...
%         'invest', 'float', true);
%     T = panelimport(fullfile(E, 'gdp.csv'), 'dpcomma', true);
%     assert(numel(T.value) == 6 && sum(isnan(T.value)) == 1)
%     T = panelimport(fullfile(E, 'quarters.xlsx'));
%     T = panelimport(fullfile(E, 'sp500.csv'));
%     f = fullfile(E, 'weo.xls');
%     T = panelimport(f);
%     [T, info] = panelimport(f, 'panel', 'iso', 'keep', ...
%         'country', 'series', 'weosubjectcode', 'labels', ...
%         'subjectdescriptor units');
%     [T, info] = panelimport(f, 'regex', 'CZE|SVK', 'encode', ...
%         'Czechia|Slovakia', 'panel', 'iso', 'series', 'weosubjectcode');
%     assert(info.N_g == 2 && info.T == 2 && info.N == 4)
%
%   Select the first two firms and the first two years, including the
%   header and firm column. The header is counted from the first row
%   of the selection. Formatting outside the data does not extend it.
%     [T, info] = panelimport(fullfile(E, 'grunfeld.xlsx'), ...
%         'cellrange', 'A1:C3', 'generate', 'invest');
%     assert(info.header == 1 && numel(T.invest) == 4)
%     disp([T.year T.invest])
%
%   MATLAB reads Excel workbooks with readcell; GNU Octave reads them
%   (.xlsx, .xlsm and the binary .xls) with readers of the package, without
%   the io package or Java; see README.md.
%
%   The same command exists for Stata (xtimportu), R (rpanelimport),
%   Python (pypanelimport) and Julia (PanelImport.jl); see README.md and
%   https://github.com/econcz/mpanelimport.
%
%   See also READCELL, READTABLE.

%   mpanelimport 2.0.4, port of the Stata command xtimportu 2.0.2.

    try
        [T, info] = import_(file, varargin{:});
    catch e
        rc_error_(e);
    end
end

% ------------------------------------------------------------------------
% every error carries Stata's return code: the identifier panelimport:r<rc>
% and a message that ends with " (r(<rc>))"
function rc_error_(e)
    t = regexp(e.identifier, '^panelimport:r(\d+)$', 'tokens', 'once');
    if isempty(t)
        rc = '198';                     % an error of preformat(), ...
    else
        rc = t{1};
    end
    msg = e.message;
    sfx = sprintf(' (r(%s))', rc);
    if numel(msg) < numel(sfx) || ~strcmp(msg(end - numel(sfx) + 1:end), sfx)
        msg = [msg, sfx];
    end
    error(struct('identifier', ['panelimport:r', rc], 'message', msg));
end

function [T, info] = import_(file, varargin)
    o = options_(varargin);
    o.notes = containers.Map('KeyType', 'double', 'ValueType', 'any');
    if xu_text_('octave')
        o.cache = [];                   % slow to fill in Octave
    else
        o.cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
    end
    if isa(file, 'string'), file = char(file); end
    if ~ischar(file) || isempty(file)
        error('panelimport:r198', 'a file name is required');
    end
    if ~exist(file, 'file')
        error('panelimport:r601', 'file %s not found', file);
    end
    % the type: the extension, as the subcommands of xtimportu
    typ = lower(o.type);
    if isempty(typ)
        [~, ~, ext] = fileparts(file);
        switch lower(ext)
            case {'.xls', '.xlsx', '.xlsm'}
                typ = 'excel';
            case '.dta'
                typ = 'dta';
            otherwise
                typ = 'delimited';
        end
    end
    if strncmp(typ, 'exc', 3), typ = 'excel'; end
    if strncmp(typ, 'delim', 5), typ = 'delimited'; end
    if strcmp(typ, 'use'), typ = 'dta'; end
    if ~any(strcmp(typ, {'excel', 'delimited', 'dta'}))
        error('panelimport:r198', 'type must be excel, delimited or dta');
    end
    o.enc = ''; o.dlm = '';
    pre = {};                           % notes before the parser
    hdr = 0;
    sheets = {};
    if any(strcmp(typ, {'excel', 'delimited'}))
        kind = xu_read_('kind', file);
        if strcmp(kind, 'markup')
            error('panelimport:r610', '%s is an HTML or XML file, not a table', ...
                file);
        end
        if strcmp(typ, 'excel') && strcmp(kind, 'text')
            pre{end + 1} = sprintf(['note: %s is a text file; it is read ', ...
                'as delimited'], file);
            typ = 'delimited';
        end
    end
    switch typ
        case 'excel'
            if isempty(o.sheet)
                % without sheet, the other sheets are tried in turn
                sheets = xu_read_('sheets', file);
                sh = sheets{1};
            else
                sh = o.sheet;
            end
            [G, vn] = xu_read_('excel', file, sh, o.cellrange);
        case 'delimited'
            enc = o.encoding; dlm = o.delimiter;
            if isempty(enc)
                enc = xu_read_('enc', file);
                o.enc = enc;
            end
            if isempty(dlm)
                dlm = xu_read_('delim', file, enc);
                o.dlm = dlm;
            end
            [G, vn] = xu_read_('delimited', file, enc, dlm);
        case 'dta'
            [G, vn] = xu_read_('dta', file);
            hdr = 1;
    end
    G = pre_(G, o);
    % find the header, the identifiers, the periods and the values
    i = 1;
    nsh = numel(sheets);
    R = [];
    while i < nsh
        try
            R = xu_core_(G, vn, hdr, o);
            break
        catch e
            if ~strcmp(e.identifier, 'panelimport:r459')
                show_notes_(o, pre);
                rethrow(e);
            end
        end
        remove(o.notes, keys(o.notes));
        i = i + 1;
        pre{end + 1} = sprintf(['note: no time periods in sheet "%s"; ', ...
            'sheet "%s" is read'], sheets{i - 1}, sheets{i});
        [G, vn] = xu_read_('excel', file, sheets{i}, o.cellrange);
        G = pre_(G, o);
    end
    if isempty(R)
        try
            R = xu_core_(G, vn, hdr, o);
        catch e
            show_notes_(o, pre);
            rethrow(e);
        end
    end
    if R.dc
        o.notes(o.notes.Count + 1) = ['note: commas were read as decimal ', ...
            'separators (no cell has a decimal point)'];
    end
    notes = show_notes_(o, pre);
    % the result, sorted by the units and the time variable
    cols = sort_(R.cols, R.sortby, R.tnum);
    info = R.info;
    info.variables = {cols.name};
    info.labels = {cols.label};
    info.notes = notes(:)';
    T = result_(cols, R.F, o);
    if ~isempty(o.postformat)
        T = o.postformat(T);
    end
end

% ------------------------------------------------------------------------
function o = options_(args)
    d = struct('type', '', 'panel', [], 'keep', [], 'series', [], ...
        'labels', [], 'regex', '', 'encode', '', 'timevar', [], ...
        'tformat', '', 'tfrequency', '', 'tstring', false, ...
        'generate', '', 'float', false, 'ignore', '', 'percent', false, ...
        'dpcomma', false, 'tostring', false, 'missing', [], ...
        'noempty', false, 'aggregate', '', 'sheet', '', 'cellrange', '', ...
        'encoding', '', 'delimiter', '', 'preformat', [], ...
        'postformat', [], 'quiet', false, 'output', '');
    if numel(args) == 1 && isstruct(args{1})
        s = args{1};
        f = fieldnames(s);
        args = cell(1, 2 * numel(f));
        args(1:2:end) = f;
        args(2:2:end) = struct2cell(s);
    end
    if mod(numel(args), 2)
        error('panelimport:r198', 'options must be name-value pairs');
    end
    o = d;
    names = fieldnames(d);
    alias = struct('panelvar', 'panel', 'tfreq', 'tfrequency', ...
        'gen', 'generate', 'delimiters', 'delimiter', 'agg', 'aggregate');
    for k = 1:2:numel(args)
        n = args{k};
        if isa(n, 'string'), n = char(n); end
        if ~ischar(n)
            error('panelimport:r198', 'option names must be text');
        end
        n = lower(n);
        if isfield(alias, n), n = alias.(n); end
        if ~any(strcmp(names, n))
            error('panelimport:r198', 'unknown option %s', args{k});
        end
        v = args{k + 1};
        if isa(v, 'string')
            if isscalar(v), v = char(v); else, v = cellstr(v); end
        end
        o.(n) = v;
    end
    for n = {'panel', 'keep', 'series', 'labels', 'timevar'}
        o.(n{1}) = spec_(o.(n{1}));
    end
    for n = {'tstring', 'float', 'percent', 'dpcomma', 'tostring', ...
            'noempty', 'quiet'}
        v = o.(n{1});
        if ~(islogical(v) || isnumeric(v)) || ~isscalar(v)
            error('panelimport:r198', '%s must be true or false', n{1});
        end
        o.(n{1}) = logical(v);
    end
    for n = {'type', 'regex', 'encode', 'tformat', 'tfrequency', ...
            'generate', 'ignore', 'aggregate', 'cellrange', 'encoding', ...
            'delimiter', 'output'}
        v = o.(n{1});
        if isempty(v), v = ''; end
        if ~ischar(v)
            error('panelimport:r198', '%s must be text', n{1});
        end
        o.(n{1}) = v;
    end
    if isnumeric(o.sheet) && ~isempty(o.sheet)
        o.sheet = o.sheet;              % a sheet number
    elseif isempty(o.sheet)
        o.sheet = '';
    end
    m = o.missing;
    if ischar(m)
        m = regexp(strtrim(m), '\s+', 'split');
    end
    if isempty(m) || (iscell(m) && all(cellfun('isempty', m)))
        m = {};
    end
    o.missing = lower(m(:)');
    o.aggregate = lower(strtrim(o.aggregate));
    if ~any(strcmp(o.aggregate, {'', 'mean', 'sum', 'first', 'last', ...
            'min', 'max'}))
        error('panelimport:r198', ...
            'aggregate() must be mean, sum, first, last, min or max');
    end
    if ~isempty(o.aggregate) && o.tostring
        error('panelimport:r198', ...
            'option aggregate() may not be combined with tostring');
    end
    if o.tostring && (o.float || ~isempty(o.ignore) || o.percent || o.dpcomma)
        error('panelimport:r198', ['options float, ignore(), percent and ', ...
            'dpcomma may not be combined with tostring']);
    end
    if ~isempty(o.preformat) && ~isa(o.preformat, 'function_handle')
        error('panelimport:r198', 'preformat must be a function handle');
    end
    if ~isempty(o.postformat) && ~isa(o.postformat, 'function_handle')
        error('panelimport:r198', 'postformat must be a function handle');
    end
    o.output = lower(o.output);
    if isempty(o.output)
        if xu_text_('octave') || ~exist('table', 'class') && ...
                ~exist('table', 'file')
            o.output = 'struct';
        else
            o.output = 'table';
        end
    end
    if ~any(strcmp(o.output, {'table', 'struct'}))
        error('panelimport:r198', 'output must be table or struct');
    end
end

function c = spec_(v)
    if isempty(v)
        c = {};
    elseif ischar(v)
        c = regexp(strtrim(v), '\s+', 'split');
        c = c(~cellfun('isempty', c));
    elseif iscell(v)
        c = cellfun(@char, v(:)', 'UniformOutput', false);
        c = c(~cellfun('isempty', c));
    else
        error('panelimport:r198', 'columns must be given as text');
    end
end

function G = pre_(G, o)
    if ~isempty(o.preformat)
        G = o.preformat(G);
        if ~iscell(G)
            error('panelimport:r198', 'preformat must return a cell array');
        end
    end
end

% the notes (as Stata prints them), printed unless quiet
function notes = show_notes_(o, pre)
    notes = pre;
    if o.notes.Count
        k = sort(cell2mat(keys(o.notes)));
        for i = 1:numel(k)
            notes{end + 1} = o.notes(k(i)); %#ok<AGROW>
        end
    end
    if ~o.quiet
        for i = 1:numel(notes)
            fprintf('%s\n', notes{i});
        end
    end
end

% Stata's sort: strings in byte order, numbers ascending, missing last
function cols = sort_(cols, by, tnum)
    if isempty(cols), return; end
    n = numel(cols(1).data);
    names = {cols.name};
    K = zeros(n, numel(by));
    for j = 1:numel(by)
        c = cols(strcmp(names, by{j}));
        if c.istime && numel(tnum) == n
            x = tnum;                   % time order, also with tstring
            x(isnan(x)) = Inf;
            K(:, j) = x;
        elseif c.isstr
            [~, ~, K(:, j)] = unique(c.data);
        else
            x = c.data;
            x(isnan(x)) = Inf;
            K(:, j) = x;
        end
    end
    [~, p] = sortrows([K, (1:n)']);
    for j = 1:numel(cols)
        cols(j).data = cols(j).data(p);
    end
end

function T = result_(cols, F, o)
    octave = xu_text_('octave');
    S = struct();
    data = cell(1, numel(cols));
    for j = 1:numel(cols)
        c = cols(j);
        x = c.data;
        if c.istime && ~c.isstr && F ~= 1
            [y, m, d] = xu_time_('first', x, F);
            if octave || strcmp(o.output, 'struct') && ...
                    ~exist('datetime', 'class') && ~exist('datetime', 'file')
                x = datenum(y, m, d);
            else
                x = datetime(y, m, d);
                x.Format = 'yyyy-MM-dd';
            end
        elseif o.float && c.isvalue && ~c.isstr
            x = single(x);              % values stored as float
        end
        data{j} = x;
    end
    if strcmp(o.output, 'struct')
        for j = 1:numel(cols)
            n = cols(j).name;
            try
                S.(n) = data{j};
            catch
                % MATLAB: a name that is not a MATLAB identifier (země, _x)
                n = matlab.lang.makeValidName(n);
                n = matlab.lang.makeUniqueStrings(n, fieldnames(S));
                S.(n) = data{j};
            end
        end
        T = S;
    else
        T = table(data{:}, 'VariableNames', {cols.name});
        T.Properties.VariableDescriptions = {cols.label};
    end
end
