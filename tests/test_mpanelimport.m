function test_mpanelimport()
%TEST_MPANELIMPORT Tests of panelimport in MATLAB and GNU Octave: the
%   examples of the help of Stata's xtimportu, the options, the readers
%   and the errors. Run from the folder mpanelimport/tests; test_cases
%   compares the reference cases with Stata.
    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..'));
    D = fullfile(here, 'data', 'in');
    octave = exist('OCTAVE_VERSION', 'builtin') ~= 0;
    tmp = tempname;
    mkdir(tmp);
    cln = onCleanup(@() rmdir(tmp, 's'));
    q = {'quiet', true, 'output', 'struct'};
    n = 0;

    % Example 2: a semicolon-delimited file with a title, decimal commas,
    % a missing-value code and a note below the data
    f = put_(tmp, 'gdp.csv', sprintf(['Table 1. Real GDP growth, percent\n\n', ...
        'Country;2020Q1;2020Q2;2020Q3\nAustria;-2,4;-11,8;11,3\n', ...
        'Czechia;-3,1;-8,9;n/a\n\nNote: preliminary\n']));
    [T, info] = panelimport(f, 'dpcomma', true, q{:});
    n = n + ok_(isequal(T.unit, {'Austria'; 'Austria'; 'Austria'; ...
        'Czechia'; 'Czechia'; 'Czechia'}));
    n = n + ok_(isequaln(T.value, [-2.4; -11.8; 11.3; -3.1; -8.9; NaN]));
    n = n + ok_(info.header == 2 && strcmp(info.first, '2020q1') && ...
        strcmp(info.last, '2020q3') && strcmp(info.delimiter, ';') && ...
        strcmp(info.freq, 'quarterly') && strcmp(info.layout, 'wide'));
    % decimal commas are detected without dpcomma (with a note)
    [T2, info] = panelimport(f, q{:});
    n = n + ok_(isequaln(T2.value, T.value) && ...
        any(strncmp(info.notes, 'note: commas were read', 22)));
    % tstring: the periods as labels
    T = panelimport(f, 'dpcomma', true, 'tstring', true, q{:});
    n = n + ok_(isequal(T.quarter(1:3), {'2020-Q1'; '2020-Q2'; '2020-Q3'}));
    % the first day of a quarter
    T = panelimport(f, 'dpcomma', true, q{:});
    if octave
        n = n + ok_(T.quarter(2) == datenum(2020, 4, 1));
    else
        n = n + ok_(T.quarter(2) == datetime(2020, 4, 1));
    end

    % Example 3: a header of two rows, years over quarters (merged years)
    f = put_(tmp, 'two.csv', sprintf(['Region,2020,,,,2021,\n,Q1,Q2,Q3,Q4,', ...
        'Q1,Q2\nNorth,1,2,3,4,5,6\nSouth,7,8,9,10,11,12\n']));
    [T, info] = panelimport(f, q{:});
    n = n + ok_(isequal(T.value', 1:12) && info.T == 6 && ...
        strcmp(info.first, '2020q1') && strcmp(info.last, '2021q2'));
    % positional periods: years repeated and tfrequency('Q')
    f = put_(tmp, 'pos.csv', sprintf(['Region,2020,2020,2020,2020,2021,2021\n', ...
        'North,1,2,3,4,5,6\n']));
    [T, info] = panelimport(f, 'tfrequency', 'Q', q{:});
    n = n + ok_(isequal(T.value', 1:6) && strcmp(info.last, '2021q2'));
    [~, info] = panelimport(f, q{:});
    n = n + ok_(info.T == 2 && info.N == 2);

    % Example 5: the layout of the IMF World Economic Outlook database
    % (tab-delimited text with an .xls extension)
    tab = char(9);
    rows = {{'WEO Country Code', 'ISO', 'WEO Subject Code', 'Country', ...
        'Subject Descriptor', 'Units', '2020', '2021', 'Estimates Start After'}, ...
        {'935', 'CZE', 'NGDP_RPCH', 'Czech Republic', ...
        'Gross domestic product, constant prices', 'Percent change', '-5.5', ...
        '3.5', '2021'}, ...
        {'935', 'CZE', 'LUR', 'Czech Republic', 'Unemployment rate', ...
        'Percent of total labor force', '2.6', '2.8', '2021'}, ...
        {'936', 'SVK', 'NGDP_RPCH', 'Slovak Republic', ...
        'Gross domestic product, constant prices', 'Percent change', '-3.3', ...
        '4.9', '2021'}, ...
        {'936', 'SVK', 'LUR', 'Slovak Republic', 'Unemployment rate', ...
        'Percent of total labor force', '6.7', 'n/a', '2021'}};
    txt = '';
    for i = 1:numel(rows)
        txt = [txt, strjoin(rows{i}, tab), char(10)]; %#ok<AGROW>
    end
    txt = [txt, char(10), ...
        'International Monetary Fund, World Economic Outlook Database', char(10)];
    f = put_(tmp, 'weo.xls', txt);
    [T, info] = panelimport(f, q{:});
    n = n + ok_(isequal(info.panelvar, 'weocountrycode iso weosubjectcode') ...
        && strcmp(info.keep, 'estimatesstartafter') && info.N == 8 && ...
        any(strncmp(info.notes, 'note: ', 6)) && isequal(T.weocountrycode(1), 935));
    n = n + ok_(isequaln(T.value', [2.6, 2.8, -5.5, 3.5, 6.7, NaN, -3.3, 4.9]));
    [T, info] = panelimport(f, 'panel', 'iso', 'keep', 'country', 'series', ...
        'weosubjectcode', 'labels', 'subjectdescriptor units', q{:});
    n = n + ok_(isequal(fieldnames(T)', {'unit', 'country', 'year', 'lur', ...
        'ngdp_rpch'}) && strcmp(info.varlist, 'lur ngdp_rpch'));
    n = n + ok_(strcmp(info.labels{4}, ...
        'Unemployment rate; Percent of total labor force'));
    n = n + ok_(isequaln(T.lur', [2.6, 2.8, 6.7, NaN]));
    % columns given as header text, as Excel letters and as v1, v2, ...
    [~, i1] = panelimport(f, 'panel', 'ISO', 'series', 'C', q{:});
    [~, i2] = panelimport(f, 'panel', {'v2'}, 'series', {'WEO Subject Code'}, ...
        q{:});
    n = n + ok_(strcmp(i1.varlist, 'lur ngdp_rpch') && ...
        strcmp(i2.varlist, 'lur ngdp_rpch'));
    % Example 6: regex() and encode()
    [T, info] = panelimport(f, 'regex', 'CZE|SVK', 'encode', ...
        'Czechia|Slovakia', 'panel', 'iso', 'series', 'weosubjectcode', q{:});
    n = n + ok_(isequal(T.unit, {'Czechia'; 'Czechia'; 'Slovakia'; ...
        'Slovakia'}) && info.N_g == 2);
    [T, info] = panelimport(f, 'regex', 'SVK', 'panel', 'iso', ...
        'series', 'weosubjectcode', 'generate', 'x_', q{:});
    n = n + ok_(info.N == 2 && strcmp(info.varlist, 'x_lur x_ngdp_rpch') ...
        && isfield(T, 'x_lur'));
    % a table in MATLAB, with the labels as VariableDescriptions
    if ~octave
        T = panelimport(f, 'panel', 'iso', 'series', 'weosubjectcode', ...
            'labels', 'units', 'quiet', true);
        n = n + ok_(isa(T, 'table') && strcmp( ...
            T.Properties.VariableDescriptions{3}, 'Percent of total labor force'));
    end

    % long tables: daily data, months to years with aggregate()
    f = put_(tmp, 'long.csv', sprintf(['date,value\n2020-01-15,1\n', ...
        '2020-02-15,2\n2020-03-15,3\n2021-01-15,4\n']));
    [T, info] = panelimport(f, q{:});
    n = n + ok_(strcmp(info.freq, 'daily') && strcmp(info.layout, 'long') ...
        && strcmp(info.first, '15jan2020') && numel(T.value) == 4);
    [T, info] = panelimport(f, 'tfrequency', 'Y', 'aggregate', 'mean', q{:});
    n = n + ok_(isequal(T.year, [2020; 2021]) && ...
        isequal(T.value, [2; 4]) && info.duplicates == 2);
    [T, ~] = panelimport(f, 'tfrequency', 'Y', 'aggregate', 'sum', q{:});
    n = n + ok_(isequal(T.value, [6; 4]));
    [T, ~] = panelimport(f, 'tfrequency', 'Y', q{:});
    n = n + ok_(isequal(T.value, [1; 4]));
    [T, info] = panelimport(f, 'tfrequency', 'M', q{:});
    n = n + ok_(strcmp(info.freq, 'monthly') && strcmp(info.last, '2021m1') ...
        && numel(T.value) == 4);
    % first days of months are months; weeks and half years
    f = put_(tmp, 'mon.csv', sprintf('d,x\n01/01/2020,1\n01/02/2020,2\n'));
    [~, info] = panelimport(f, q{:});
    n = n + ok_(strcmp(info.freq, 'monthly') && strcmp(info.last, '2020m2'));
    f = put_(tmp, 'w.csv', sprintf('week,x\n2020w1,1\n2020w2,2\n2020w52,3\n'));
    [T, info] = panelimport(f, q{:});
    n = n + ok_(strcmp(info.freq, 'weekly') && strcmp(info.last, '2020w52'));
    if octave
        n = n + ok_(T.week(3) == datenum(2020, 12, 23));
    else
        n = n + ok_(T.week(3) == datetime(2020, 12, 23));
    end
    f = put_(tmp, 'h.csv', sprintf('id,2020H1,2020H2,H1 2021\nA,1,2,3\n'));
    [~, info] = panelimport(f, q{:});
    n = n + ok_(strcmp(info.freq, 'half-yearly') && strcmp(info.last, '2021h1'));
    % tformat(): a mask
    f = put_(tmp, 'mask.csv', sprintf('id,2020.1,2020.2\nA,1,2\n'));
    [~, info] = panelimport(f, 'tformat', 'YQ', q{:});
    n = n + ok_(strcmp(info.freq, 'quarterly') && strcmp(info.last, '2020q2'));
    f = put_(tmp, 'dmy.csv', sprintf('day,x\n05-02-2020,1\n06-02-2020,2\n'));
    [~, info] = panelimport(f, 'tformat', 'DMY', q{:});
    n = n + ok_(strcmp(info.first, '05feb2020'));

    % values: codes, thousands, parentheses, percent, ignore, missing
    f = put_(tmp, 'v.csv', sprintf(['id,2019,2020,2021\n', ...
        'A,"1,234.5",(6),12%%\nB,n/a,--,7 p\nC,#N/A,..,ZZ\n']));
    [T, info] = panelimport(f, q{:});
    n = n + ok_(isequaln(T.value', [1234.5, -6, 12, NaN, NaN, 7, NaN, NaN, NaN]));
    n = n + ok_(info.nonnumeric == 1);
    [T, info] = panelimport(f, 'missing', 'zz', 'percent', true, q{:});
    n = n + ok_(info.nonnumeric == 0 && abs(T.value(3) - 0.12) < 1e-15);
    [T, ~] = panelimport(f, 'tostring', true, q{:});
    n = n + ok_(iscell(T.value) && strcmp(T.value{1}, '1,234.5'));
    [T, ~] = panelimport(f, 'noempty', true, q{:});
    n = n + ok_(numel(T.value) == 4);
    [T, ~] = panelimport(f, 'float', true, q{:});
    n = n + ok_(isa(T.value, 'single'));
    f = put_(tmp, 'ign.csv', sprintf('id,2019,2020\nA,$1,$2\n'));
    [T, ~] = panelimport(f, 'ignore', '$', q{:});
    n = n + ok_(isequal(T.value, [1; 2]));
    % identifiers with leading zeros stay text; others are numbers
    f = put_(tmp, 'z.csv', sprintf('id,2019,2020\n001,1,2\n002,3,4\n'));
    T = panelimport(f, q{:});
    n = n + ok_(iscell(T.unit) && strcmp(T.unit{1}, '001'));

    % encodings and delimiters: latin1, UTF-16LE with a byte-order mark,
    % and given ones
    f = put_(tmp, 'l1.csv', uint8([112 97 237 115 59 50 48 49 57 59 50 48 50 ...
        48 10 69 115 112 97 241 97 59 49 44 53 59 50 44 53 10]));
    [T, info] = panelimport(f, q{:});
    n = n + ok_(strcmp(info.encoding, 'latin1') && isequal(T.value, ...
        [1.5; 2.5]) && ...
        strcmp(T.unit{1}, ['Espa', xu_char_(241), 'a']));
    [~, info] = panelimport(f, 'encoding', 'latin1', 'delimiter', ';', q{:});
    n = n + ok_(isempty(info.encoding) && isempty(info.delimiter));
    u = ['id', tab, '2019', tab, '2020', char(10), 'A', tab, '1', tab, '2', ...
        char(10)];
    b = [255 254 reshape([double(u); zeros(1, numel(u))], 1, [])];
    f = put_(tmp, 'u16.txt', uint8(b));
    [T, info] = panelimport(f, q{:});
    n = n + ok_(strcmp(info.encoding, 'utf-16le') && ...
        strcmp(info.delimiter, 'tab') && isequal(T.value, [1; 2]));
    % quoted cells with delimiters and line breaks
    f = put_(tmp, 'qnl.csv', sprintf(['country,note,2019,2020\n', ...
        'A,"line1\nline2",1,2\nB,"x, ""y""",3,4\n']));
    [T, ~] = panelimport(f, 'keep', 'note', q{:});
    n = n + ok_(strcmp(T.note{3}, 'x, "y"') && ...
        strcmp(T.note{1}, sprintf('line1\nline2')));

    % the readers of Excel workbooks and Stata datasets
    [T, info] = panelimport(fullfile(D, 'syn', 'x1.xlsx'), q{:});
    n = n + ok_(info.header == 4 && isequal(T.unit(1), {'Austria'}) && ...
        isequaln(T.value(1:3), [1.5; 2; NaN]));
    [~, info] = panelimport(fullfile(D, 'syn2', 'dates.xlsx'), q{:});
    n = n + ok_(strcmp(info.freq, 'quarterly') && info.header == 3);
    [~, info] = panelimport(fullfile(D, 'syn2', 'dates.xlsx'), 'sheet', 'S2', q{:});
    n = n + ok_(strcmp(info.freq, 'yearly'));
    [~, info] = panelimport(fullfile(D, 'syn2', 'dates.xlsx'), 'cellrange', ...
        'A3:D5', q{:});
    n = n + ok_(info.header == 1 && info.N == 6);
    [T, info] = panelimport(fullfile(D, 'wb3', 'api.xls'), q{:});
    n = n + ok_(info.N == 198 && info.header == 4 && iscell(T.unit));
    [T, info] = panelimport(fullfile(D, 'syn', 'r.dta'), q{:});
    n = n + ok_(info.N == 6 && info.header == 0 && isfield(T, 'value'));

    % preformat and postformat
    f = put_(tmp, 'pre.csv', sprintf('junk,1999\nid,2019,2020\nA,1,2\n'));
    [~, info] = panelimport(f, 'preformat', @(G) G(2:end, :), q{:});
    n = n + ok_(info.header == 1 && info.N == 2);
    T = panelimport(f, 'postformat', @(T) T, q{:});
    n = n + ok_(isstruct(T));
    % options as a struct, and the notes printed unless quiet
    s = struct('dpcomma', true, 'quiet', true, 'output', 'struct');
    [~, info] = panelimport(fullfile(D, 'syn', 'semi.csv'), s);
    n = n + ok_(info.N == 6);
    out = evalc('panelimport(fullfile(D, ''syn'', ''semi.csv''));');
    n = n + ok_(~isempty(strfind(out, '(wide table, header in row 1'))); %#ok<STREMP>
    out = evalc('panelimport(fullfile(D, ''syn'', ''semi.csv''), ''quiet'', true);');
    n = n + ok_(isempty(out));

    % errors carry Stata's return codes
    n = n + ok_(throws_(@() panelimport(f, 'aggregate', 'median'), 198));
    n = n + ok_(throws_(@() panelimport(f, 'aggregate', 'mean', ...
        'tostring', true), 198));
    n = n + ok_(throws_(@() panelimport(f, 'float', true, 'tostring', ...
        true), 198));
    n = n + ok_(throws_(@() panelimport(f, 'nosuch', 1), 198));
    n = n + ok_(throws_(@() panelimport(f, 'tfrequency', 'X'), 198));
    n = n + ok_(throws_(@() panelimport(f, 'panel', 'nosuch', 'quiet', ...
        true), 111));
    g = put_(tmp, 'long2.csv', sprintf('date,v\n2020-01-15,1\n2020-02-15,2\n'));
    n = n + ok_(throws_(@() panelimport(g, 'series', 'v', 'quiet', true), 198));
    g = put_(tmp, 'page.csv', sprintf('<!DOCTYPE html>\n<html></html>\n'));
    n = n + ok_(throws_(@() panelimport(g), 610));
    g = put_(tmp, 'none.csv', sprintf('a,b\nc,d\n'));
    n = n + ok_(throws_(@() panelimport(g, 'quiet', true), 459));
    g = put_(tmp, 'tot.csv', sprintf(['id,2020,2020,2020,2020,2020,2021\n', ...
        'A,1,2,3,4,10,5\n']));
    n = n + ok_(throws_(@() panelimport(g, 'tfrequency', 'Q', 'quiet', ...
        true), 198));
    n = n + ok_(throws_(@() panelimport(fullfile(tmp, 'nosuch.csv')), 601));

    % version 2.0.2
    % a time column without periods: r(459), before any grouping
    g = put_(tmp, 'nodates.csv', sprintf('id,obs,price\nX,alpha,1\nX,omega,2\n'));
    n = n + ok_(throws_(@() panelimport(g, 'timevar', 'obs', 'quiet', true), ...
        459, 'no time periods found in the time column (r(459))'));
    g = put_(tmp, 'compact.csv', sprintf('id,d,v\nX,20240228,1\nX,20240229,2\n'));
    n = n + ok_(throws_(@() panelimport(g, 'timevar', 'd', 'quiet', true), 459));
    [~, info] = panelimport(g, 'timevar', 'd', 'tformat', 'YMD', q{:});
    n = n + ok_(strcmp(info.freq, 'daily') && strcmp(info.last, '29feb2024'));
    % the header of a long table is found before the frequency is selected
    g = put_(tmp, 'mid.csv', sprintf(['id,obs,price\r\nX,2019,1\r\n', ...
        'X,2020M1,2\r\nX,2020M2,3\r\n']));
    [T, info] = panelimport(g, 'panel', 'id', 'timevar', 'obs', ...
        'tfrequency', 'M', q{:});
    n = n + ok_(info.header == 1 && info.N == 2 && isequal(T.price, [2; 3]) ...
        && strcmp(info.first, '2020m1') && strcmp(info.varlist, 'price'));
    [~, info] = panelimport(fullfile(D, 'ons', 'd7g7.csv'), 'tfrequency', ...
        'M', q{:});
    n = n + ok_(info.header == 8 && strcmp(info.freq, 'monthly'));
    % weeks are not converted to months, quarters or years
    g = put_(tmp, 'w2y.csv', sprintf('id,obs,price\nX,2022W1,2\nX,2022W3,3\n'));
    n = n + ok_(throws_(@() panelimport(g, 'timevar', 'obs', 'tfrequency', ...
        'Y', 'quiet', true), 459, ...
        'weekly periods cannot be converted to yearly periods (r(459))'));
    % a wide table with a single period of tfrequency()
    g = put_(tmp, 'y1.csv', sprintf('id,2021Q1,2021Q2,2021\nE,1,2,3\nW,4,5,9\n'));
    T = panelimport(g, 'tfrequency', 'Y', q{:});
    n = n + ok_(isequal(T.unit, {'E'; 'W'}) && isequal(T.year, [2021; 2021]) ...
        && isequal(T.value, [3; 9]));
    % line breaks within quoted cells are kept as in the file
    g = put_(tmp, 'eol.csv', sprintf(['id,nm,2020,2021\r\nA,"a\r\nb",1,2\r\n', ...
        'B,"c\nd",3,4\r\n']));
    T = panelimport(g, 'panel', 'id', 'keep', 'nm', q{:});
    n = n + ok_(isequal(T.nm, {sprintf('a\r\nb'); sprintf('a\r\nb'); ...
        sprintf('c\nd'); sprintf('c\nd')}) && isequal(T.value, (1:4)'));
    % a header without data rows
    g = put_(tmp, 'hdr.csv', sprintf('Area,2023,2024\n'));
    n = n + ok_(throws_(@() panelimport(g, 'quiet', true), 2000, ...
        'no data rows below the header (r(2000))'));
    % corrupt workbooks (r(603)) and a sheet that does not exist (r(601))
    n = n + ok_(throws_(@() panelimport(fullfile(D, 'new', 'corrupt.xlsx')), ...
        603));
    n = n + ok_(throws_(@() panelimport(fullfile(D, 'new', 'broken.xls')), ...
        603));
    n = n + ok_(throws_(@() panelimport(fullfile(D, 'new', 'months.xlsx'), ...
        'sheet', 'Not present'), 601, 'worksheet Not present not found (r(601))'));
    % 2.0.2: daily fallback by unit and period after a long preamble
    x = {'X,2024-02-28,2', 'X,2024-02-29,3', 'X,2024,5'};
    opts = {'panel', 'id', 'timevar', 'obs', 'tfrequency', 'Y', q{:}};
    for k = 1:2
        g = put_(tmp, 'overlap.csv', [repmat(sprintf('note,,\n'), 1, 20), ...
            sprintf('id,Obs.,price\n'), sprintf('%s\n', x{:}), ...
            sprintf('X,2025-03-04,8\nY,2024-02-28,4\nY,2024-02-29,7\n')]);
        [T, info] = panelimport(g, opts{:}, 'aggregate', 'sum');
        n = n + ok_(info.header == 21 && info.duplicates == 1);
        n = n + ok_(isequal(T.price, [5; 8; 11]));
        T = panelimport(g, opts{:});
        n = n + ok_(isequal(T.price, [5; 8; 4]));
        x = fliplr(x);
    end
    g = put_(tmp, 'mixed.csv', sprintf('id,nm,2020,2021\nA,"a\rb\r\nc\nd",1,2\n'));
    T = panelimport(g, 'panel', 'id', 'keep', 'nm', q{:});
    n = n + ok_(isequal(T.nm, repmat({sprintf('a\rb\r\nc\nd')}, 2, 1)));
    g = fullfile(D, 'new', 'months.xlsx');
    for cr = {'A0', 'B2:A2', 'A1:Z9999', 'A:C', 'A1:'}
        n = n + ok_(throws_(@() panelimport(g, 'cellrange', cr{1}), 198));
    end
    % 2.0.2: a data value cannot supply the name of the time column.
    for name = {'ghost_0_2021.csv', 'ghost_22_memo.csv'}
        g = fullfile(D, 'new', name{1});
        n = n + ok_(throws_(@() panelimport(g, 'timevar', 'ghost'), 111));
    end
    [T, info] = panelimport(fullfile(D, 'new', 'moved.csv'), ...
        'timevar', 'obs', 'panel', 'id', q{:});
    n = n + ok_(info.header == 3 && isequal(T.year, 2024) && T.price == 5);
    % Addresses are absolute; the header is relative to the import.
    for name = {'offset.xls', 'offset.xlsx'}
        g = fullfile(D, 'new', name{1});
        for cr = {'', ':E8', 'C5:E8'}
            [T, info] = panelimport(g, 'panel', 'C', 'cellrange', cr{1}, q{:});
            n = n + ok_(info.header == 1 && isequal(T.value, [11; 12; 21; 22]));
        end
        n = n + ok_(throws_(@() panelimport(g, 'cellrange', 'B4:E8'), 198));
        n = n + ok_(throws_(@() panelimport(g, 'cellrange', 'C5:E5'), 2000));
    end
    g = fullfile(D, 'new', 'row2.xlsx');
    for cr = {':C3', 'A2', 'A2:C3'}
        [T, info] = panelimport(g, 'cellrange', cr{1}, q{:});
        n = n + ok_(info.header == 1 && isequal(T.value, [2; 3]));
    end
    n = n + ok_(throws_(@() panelimport(g, 'cellrange', 'A1'), 198));
    fprintf('mpanelimport: %d tests passed\n', n);
end

function f = put_(d, name, x)
    f = fullfile(d, name);
    fid = fopen(f, 'w');
    if ischar(x)
        if exist('OCTAVE_VERSION', 'builtin')
            fwrite(fid, x);
        else
            fwrite(fid, unicode2native(x, 'UTF-8'));
        end
    else
        fwrite(fid, x);
    end
    fclose(fid);
end

function c = xu_char_(cp)
    if exist('OCTAVE_VERSION', 'builtin')
        c = native2unicode(uint8(cp), 'ISO-8859-1');
    else
        c = char(cp);
    end
end

function r = ok_(c)
    if ~c
        st = dbstack;
        error('test_mpanelimport:fail', 'test failed at line %d', st(2).line);
    end
    r = 1;
end

% an error with the identifier panelimport:r<rc>, a message that ends
% with " (r(<rc>))" and, if given, this message
function r = throws_(f, rc, msg)
    r = false;
    try
        evalc('f();');
    catch err
        sfx = sprintf(' (r(%d))', rc);
        m = err.message;
        r = strcmp(err.identifier, sprintf('panelimport:r%d', rc)) && ...
            numel(m) >= numel(sfx) && strcmp(m(end - numel(sfx) + 1:end), sfx);
        if nargin > 2
            r = r && strcmp(m, msg);
        end
        if ~r
            fprintf('unexpected error %s: %s\n', err.identifier, err.message);
        end
    end
end
