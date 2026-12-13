function test_cases(ids)
%TEST_CASES Runs the reference cases of Stata's xtimportu 2.0.2 shipped in
%   tests/data (cases.json, the input files in data/in and Stata's results
%   in data/stata) and compares the results of panelimport with them: the
%   stored results, the names, types and labels of the variables (the
%   first 80 characters of the labels, Stata's limit) and every cell
%   (numbers within a relative 1e-10), or the error: its identifier
%   panelimport:r<rc> and the end of its message, " (r(<rc>))". Run
%   from the folder mpanelimport/tests in MATLAB or GNU Octave;
%   test_cases({'id', ...}) runs some of the cases.
    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..'));
    D = fullfile(here, 'data');
    cases = jsondecode(fileread(fullfile(D, 'cases.json')));
    if iscell(cases), cases = [cases{:}]; end
    if nargin < 1 || isempty(ids), ids = {cases.id}; end
    if ischar(ids), ids = {ids}; end
    nok = 0; nrun = 0; bad = {};
    for k = 1:numel(cases)
        c = cases(k);
        if ~any(strcmp(ids, c.id)), continue; end
        nrun = nrun + 1;
        msg = check_(c, D);
        if isempty(msg)
            nok = nok + 1;
        else
            bad{end + 1} = sprintf('%s: %s', c.id, msg); %#ok<AGROW>
            fprintf('FAIL %-16s %s\n', c.id, msg);
        end
    end
    fprintf('mpanelimport: %d of %d cases agree with Stata\n', nok, nrun);
    if ~isempty(bad)
        error('test_cases:fail', '%d case(s) differ from Stata', numel(bad));
    end
end

function msg = check_(c, D)
    msg = '';
    args = {'type', c.type, 'quiet', true, 'output', 'struct'};
    if isstruct(c.options)
        f = fieldnames(c.options);
        for i = 1:numel(f)
            args = [args, {f{i}, c.options.(f{i})}]; %#ok<AGROW>
        end
    end
    [rm, rv] = meta_(fullfile(D, 'stata', [c.id, '.meta']));
    try
        [T, info] = panelimport(fullfile(D, 'in', c.file), args{:});
    catch e
        if ~strcmp(rm.rc, '0')
            % Stata fails too; the identifier and the end of the message
            % carry its return code
            sfx = sprintf(' (r(%s))', rm.rc);
            if ~strcmp(e.identifier, ['panelimport:r', rm.rc]) || ...
                    numel(e.message) < numel(sfx) || ...
                    ~strcmp(e.message(end - numel(sfx) + 1:end), sfx)
                msg = sprintf('error %s (%s), Stata r(%s)', e.identifier, ...
                    e.message, rm.rc);
            end
        else
            msg = ['the port fails: ', e.message];
        end
        return
    end
    if ~strcmp(rm.rc, '0')
        msg = sprintf('Stata fails (rc %s), the port does not', rm.rc);
        return
    end
    for k = {'N', 'N_g', 'T', 'header', 'nonnumeric', 'duplicates'}
        if ~strcmp(rm.(k{1}), sprintf('%d', info.(k{1})))
            msg = sprintf('%s: Stata %s, port %d', k{1}, rm.(k{1}), info.(k{1}));
            return
        end
    end
    for k = {'first', 'last', 'freq', 'layout', 'varlist', 'timevar', ...
            'panelvar', 'keep', 'encoding', 'delimiter'}
        if ~eq_(rm.(k{1}), info.(k{1}))
            msg = sprintf('%s: Stata ''%s'', port ''%s''', k{1}, rm.(k{1}), ...
                info.(k{1}));
            return
        end
    end
    names = info.variables;
    if ~isequal(names, rv(:, 1)')
        msg = 'the variables differ';
        return
    end
    fn = fieldnames(T);
    cols = cell(1, numel(names));
    for j = 1:numel(names)
        x = T.(fn{j});
        isstr = iscell(x);
        if isstr ~= strcmp(rv{j, 2}, 'str')
            msg = sprintf('type of %s', names{j});
            return
        end
        lab = usub_(info.labels{j}, 80);
        if ~eq_(rv{j, 3}, lab)
            msg = sprintf('label of %s: Stata ''%s'', port ''%s''', ...
                names{j}, rv{j, 3}, info.labels{j});
            return
        end
        cols{j} = cells_(x, strcmp(names{j}, info.timevar), info.freq);
    end
    ref = csv_(fullfile(D, 'stata', [c.id, '.csv']));
    if size(ref, 1) - 1 ~= info.N
        msg = sprintf('rows: Stata %d, port %d', size(ref, 1) - 1, info.N);
        return
    end
    for j = 1:numel(names)
        for i = 1:info.N
            a = ref{i + 1, j}; b = cols{j}{i};
            if ~same_(a, b)
                msg = sprintf('row %d, %s: Stata ''%s'', port ''%s''', i, ...
                    names{j}, a, b);
                return
            end
        end
    end
end

function r = eq_(a, b)
    r = strcmp(a, b) || isempty(a) && isempty(b);
end

function r = same_(a, b)
    r = eq_(a, b);
    if r, return; end
    x = str2double(a); y = str2double(b);
    r = ~isnan(x) && ~isnan(y) && abs(x - y) <= 1e-10 * max([1, abs(x), abs(y)]);
end

function [m, v] = meta_(f)
    txt = fileread_utf8_(f);
    L = regexp(txt, '\r?\n', 'split');
    m = struct(); v = cell(0, 3);
    for i = 1:numel(L)
        if isempty(L{i}), continue; end
        p = regexp(L{i}, '\t', 'split');
        if strcmp(p{1}, 'var')
            p(end + 1:4) = {''};
            if strncmp(p{3}, 'str', 3), t = 'str'; else, t = 'num'; end
            v(end + 1, :) = {p{2}, t, p{4}}; %#ok<AGROW>
        else
            if numel(p) < 2, p{2} = ''; end
            m.(p{1}) = p{2};
        end
    end
end

% the reference CSV (every cell quoted; quoted cells may hold line breaks)
function R = csv_(f)
    txt = fileread_utf8_(f);
    t = regexp(txt, '("(?:[^"]|"")*"|[^,\r\n]*)(,|\r?\n|$)', 'tokens');
    R = {};
    row = {};
    i = 0;
    for k = 1:numel(t)
        s = t{k}{1};
        if numel(t{k}) < 2, e = ''; else, e = t{k}{2}; end
        if isempty(e) && isempty(s) && isempty(row), continue; end
        if numel(s) >= 2 && s(1) == '"'
            s = strrep(s(2:end - 1), '""', '"');
        end
        row{end + 1} = s; %#ok<AGROW>
        if ~strcmp(e, ',')
            i = i + 1;
            R(i, 1:numel(row)) = row; %#ok<AGROW>
            row = {};
        end
    end
end

function t = fileread_utf8_(f)
    fid = fopen(f, 'r');
    b = fread(fid, Inf, 'uint8=>uint8')';
    fclose(fid);
    if exist('OCTAVE_VERSION', 'builtin')
        t = char(b);
    else
        t = native2unicode(b, 'UTF-8');
    end
end

function s = usub_(s, n)
    if exist('OCTAVE_VERSION', 'builtin') && any(s > 127)
        c = regexp(s, '.', 'match');
        s = [c{1:min(end, n)}];
        if isempty(s), s = ''; end
    else
        s = s(1:min(end, n));
    end
end

% the cells as the reference CSV writes them: numbers with 17 significant
% digits, missing values empty, the periods as 2020, 2020-Q1, 2020-01-31
function c = cells_(x, istime, freq)
    n = numel(x);
    c = cell(n, 1);
    if iscell(x)
        c = x(:);
        return
    end
    if istime && ~strcmp(freq, 'yearly')
        if isa(x, 'datetime')
            y = year(x); m = month(x); d = day(x);
        else
            v = datevec(x); y = v(:, 1); m = v(:, 2); d = v(:, 3);
        end
        for i = 1:n
            switch freq
                case 'half-yearly'
                    c{i} = sprintf('%d-H%d', y(i), (m(i) - 1) / 6 + 1);
                case 'quarterly'
                    c{i} = sprintf('%d-Q%d', y(i), (m(i) - 1) / 3 + 1);
                case 'monthly'
                    c{i} = sprintf('%d-M%d', y(i), m(i));
                case 'weekly'
                    doy = datenum(y(i), m(i), d(i)) - datenum(y(i), 1, 1) + 1;
                    c{i} = sprintf('%d-W%d', y(i), floor((doy - 1) / 7) + 1);
                otherwise
                    c{i} = sprintf('%04d-%02d-%02d', y(i), m(i), d(i));
            end
        end
        return
    end
    x = double(x);
    for i = 1:n
        if isnan(x(i))
            c{i} = '';
        else
            c{i} = sprintf('%.17g', x(i));
        end
    end
end
