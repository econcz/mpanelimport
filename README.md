# mpanelimport — Import of Time Series and Panel Data from Non-Trivial Files for MATLAB and GNU Octave

[![View mpanelimport on File Exchange](https://www.mathworks.com/matlabcentral/images/matlab-file-exchange.svg)](https://www.mathworks.com/matlabcentral/fileexchange/185460-mpanelimport)

![mpanelimport: from messy files to panel data](resources/mpanelimport.png)

**mpanelimport** is the MATLAB and GNU Octave version of the Stata command `xtimportu` 2.0.2. Its function `panelimport` reads a file that `readtable` alone does not turn into a panel — an Excel sheet with titles, notes and footers around the data, a CSV file with the periods in the header ("wide") or in a column ("long"), a header of two rows (years over quarters), merged cells, identifiers in several columns, several series in one table, missing-value codes such as `n/a` or `--`, thousands separators and decimal commas, the tab-delimited UTF-16 `.xls` exports of the IMF World Economic Outlook, SDMX files of Eurostat, the OECD or the ECB, or a Stata dataset — and returns one row per unit and period: the identifiers, a time variable and one or more value variables. It reproduces the results of Stata's `xtimportu` row for row and needs base MATLAB only, no toolboxes; in GNU Octave it needs no package and no Java.

The command is described in the help file of Stata's `xtimportu` (Bolotov, 2020), see [Citing](#citing). mpanelimport shares its rules with the Stata command and with the [other versions](#other-versions) for R, Python and Julia; the [MATLAB-specific differences](#matlab-specific-differences) are listed below. Changes between versions are listed in [CHANGELOG.md](CHANGELOG.md).

## Contents

- [Installation](#installation)
- [Quick Start](#quick-start)
- [How panelimport Works](#how-panelimport-works): [Reading](#reading), [Periods](#periods), [Layout](#layout), [Wide Tables](#wide-tables), [Long Tables](#long-tables), [Units](#units), [Values](#values)
- [Examples](#examples):
  [1. A Wide Excel Sheet](#1-a-wide-excel-sheet),
  [2. Decimal Commas, a Title and a Note](#2-decimal-commas-a-title-and-a-note),
  [3. A Header of Two Rows](#3-a-header-of-two-rows),
  [4. A Long Table of Daily Data](#4-a-long-table-of-daily-data),
  [5. The IMF World Economic Outlook](#5-the-imf-world-economic-outlook),
  [6. Selecting and Renaming Units](#6-selecting-and-renaming-units),
  [7. Reported Totals](#7-reported-totals-and-daily-observations),
  [8. Excel Ranges](#8-checking-an-excel-range),
  [9. Missing Observations](#9-checking-for-missing-observations)
- [User Reference](#user-reference) · [Options in Stata and the Other Versions](#options-in-stata-and-the-other-versions) · [Stored Results](#stored-results)
- [Warnings and Troubleshooting](#warnings-and-troubleshooting)
- [Limitations](#limitations)
- [MATLAB-Specific Differences](#matlab-specific-differences)
- [Tests and Parity with Stata](#tests-and-parity-with-stata)
- [Other Versions](#other-versions)
- [What's New in 2.0.4](#whats-new-in-204)
- [Citing](#citing) · [Acknowledgments](#acknowledgments) · [License](#license)

## Installation

In MATLAB, install mpanelimport from [File Exchange](https://www.mathworks.com/matlabcentral/fileexchange/185460-mpanelimport) (Add-Ons › Get Add-Ons) or open `mpanelimport.mltbx` from the [latest release](https://github.com/econcz/mpanelimport/releases/latest); either installs the toolbox and adds it to the path. In GNU Octave, install the package from the latest release and load it:

```matlab
pkg install "https://github.com/econcz/mpanelimport/releases/download/v2.0.4/mpanelimport-2.0.4.tar.gz"
pkg load mpanelimport
```

In MATLAB or GNU Octave, you can also download or clone the repository and add its folder to the path:

```matlab
addpath('/path/to/mpanelimport')
```

The conda channel `ilyabolotov` has the package `matlab-mpanelimport` (`conda install -c ilyabolotov matlab-mpanelimport`). Start MATLAB or Octave from that environment and run `addpath(fullfile(getenv('CONDA_PREFIX'), 'share', 'matlab', 'mpanelimport'))`.

In MATLAB R2026b, adding the folder of such a copy to the path prints the warning "These package root folders are on the MATLAB path, but the associated packages are not installed" because the folder has a package definition (`resources/mpackage.json`). The warning is harmless; `mpminstall('/path/to/mpanelimport')` installs the folder as a package instead, and `warning('off', 'MATLAB:mpath:uninstalledPackagesOnPath')` silences it.

mpanelimport is written for MATLAB R2019b or later (`readcell` and `sheetnames` for Excel workbooks, tables with any variable names) and is tested on MATLAB R2025b and R2026b and on GNU Octave 11.3. It needs no toolbox. In GNU Octave, Excel workbooks (`.xlsx`, `.xlsm` and the binary `.xls`) are read by readers of the package itself; neither the `io` package nor Java is needed. The tests run with `cd tests; test_mpanelimport; test_cases`.

## Quick Start

Run this block after installation. In GNU Octave, first run `pkg load
mpanelimport`. `which` locates the installed function, so the example
works from any folder.

```matlab
E = fullfile(fileparts(which('panelimport')), 'examples');
[T, info] = panelimport(fullfile(E, 'gdp.csv'), 'dpcomma', true);
disp(info.freq)
disp(T.value)
assert(info.N_g == 2 && info.T == 3 && numel(T.value) == 6)
```

The two countries have three quarters each. The values for Austria are
−2.4, −11.8 and 11.3. Czechia has −3.1, −8.9 and a missing value (`NaN`).
Use `'output', 'struct'` to get columns in a struct in both programs.

`panelimport` returns the panel, sorted by the units and the time variable, and a struct `info` with the stored results of `xtimportu` (the layout, the header row, the number of units and periods, the frequency, the names of the variables, the encoding and the delimiter, ...), the variable labels and the notes.

## How panelimport Works

### Reading

The file is read as a grid of strings, as Stata's `import excel, allstring` and `import delimited, varnames(nonames) stringcols(_all)` read it.

- **Type.** `.xls`, `.xlsx` and `.xlsm` are Excel workbooks, `.dta` a Stata dataset, everything else delimited text (`'type'` overrides it). A "workbook" that is text, such as the `.xls` exports of the WEO database, is read as delimited text (with a note), and an HTML or XML file (e.g. an error page saved under the name of a data file) is an error.
- **Delimited text.** The encoding (UTF-8, UTF-16LE/BE with or without a byte-order mark, Latin-1) and the delimiter (tab, semicolon, pipe or comma: the one whose most common count per line is shared by the most lines) are detected unless `'encoding'` or `'delimiter'` is given. Quoted cells may contain delimiters and line breaks (`""` is a quote), and the line breaks are kept as in the file (CR LF, LF or CR); if a quote is not closed, quotes bind within a line only. Empty lines are left out, as Stata does.
- **Excel.** MATLAB reads the sheet with `readcell`; GNU Octave with the readers of the package. Numbers become text with 16 significant digits, as in Stata; the grid starts at the first row and column with a value. Without `'sheet'`, a workbook whose first sheet has no periods (e.g. a README or contents sheet) is read from the next sheet that has them.
- **Stata datasets** (formats 113–115 and 117–119): the variable names form the first row of the grid; numbers are written as Stata's `%21.0g`, dates in their `%t` format.
- Empty rows and columns are dropped.

### Periods

A cell is a period if it reads as one of:

- a year: `2020`, `2020e`, `2020*`, `2020.0`, a fiscal year `2019/20` (the first year);
- a half year: `2020H1`, `2020S2`, `H1 2020`, `1H 2020`;
- a quarter: `2020Q1`, `2020-Q1`, `Q1 2020`, `1Q2020`, `2020K1`, `2020T1`, `I 2020`, `2020 IV`;
- a month: `2020M01`, `2020-01`, `01/2020`, `Jan 2020`, `January 2020`, `Jan-20`, `2020 March`;
- a week: `2020W05`, `W5 2020`;
- a day: `2020-01-31`, `31/01/2020`, `1/31/2020`, `31.01.2020`, `31jan2020`, `January 31, 2020`.

The order of day and month is taken from the cells that show it (a value above 12); otherwise day-month-year for dots and, for slashes or dashes, the order that makes every date the first of a month, then month-day-year. Days that are all first (or all last) days of months become months, quarters, half years or years, e.g. 1/1/1991, 1/1/1992, ... are years. With `'tformat'`, the cells are read with a mask instead; with `'tfrequency'`, days can be converted to years, half years, quarters or months.

### Layout

Among the first 100 rows, the header is the row with the most distinct periods, or a row of years with a row of sub-periods below it (`Q1`, `H1`, `M01`, `Jan`, `I`–`IV`), where a year extends over the empty (merged) cells to its right. Among the first 500 rows, the time column is the column whose cells are mostly periods with the most distinct ones. The table is wide if the header has at least two periods and at least as many as the time column; otherwise it is long. `'timevar'` makes it long.

### Wide Tables

The columns of the chosen frequency are kept; columns of other frequencies, such as annual totals next to quarters, are left out. With `'tfrequency'` `'Q'` (or `'H'`, `'M'`) and a header of repeated or merged years, the sub-periods are given by the position within each year. The data rows are the rows below the header with at least one number (or missing code) under the periods; titles, notes, footers and repeated headers are left out. The other columns are identifiers; their names come from the header (or the rows above it). A first column whose header joins several identifiers and the time dimension, as in the Eurostat TSV files (`freq,unit,geo\TIME_PERIOD`), is split at the commas.

### Long Tables

The rows with a period of the chosen frequency are the data; the header is the row above the first period of any frequency, or the row above it that holds the name given in `'timevar'`. A time column without any period is an error. Columns that are mostly numbers become value variables; the other columns are identifiers, all of which are kept. With `'tfrequency'`, periods of a higher frequency (half years, quarters or months, e.g. months for `'Y'`) become periods of that frequency, and `'aggregate'` combines them. For each unit and period, a reported year, half year, quarter or month takes precedence over daily observations. Where no such row exists, days can be converted to the requested frequency before aggregation. Weeks cannot be converted to these periods, nor days to weeks (459). A named time column can occur at any depth. For a name, `timevar` considers rows with at least two nonempty cells and stops before the first such row containing a recognized period. The last matching header wins, with ties in a row resolved from the left. A name found only in the data gives error 111. Columns of whole numbers that are constant within each unit next to columns that vary, such as the decimals and the unit multiplier of SDMX files, are kept as identifiers.

### Units

Without `'panel'`, the units are given by the shortest set of identifier columns that vary, from the left, that identifies the rows (with `'series'`, together with the series; in a long table, together with the period); constant identifiers, such as the frequency or the unit of an SDMX or Eurostat file, are kept as variables. A repeated row (a unit and period, or a unit, series and period, seen before) is left out, and the first one is kept; in a long table, `'aggregate'` combines the repeated rows instead. A wide table gives every unit all periods, with missing values where there are none. A single identifier is named `unit`; the time variable is named `year`, `halfyear`, `quarter`, `month`, `week` or `date`.

### Values

The default codes of missing values are an empty cell, `.`, `n/a`, `na`, `n.a.`, `nan`, `null`, `none`, `-`, `--`, `---`, en and em dashes, `..`, `...`, `x`, `:`, `ND` (no data) and the Excel errors (`#N/A`, `#VALUE!`, ...). Blanks (also non-breaking), apostrophes and commas between groups of three digits are removed (`1,234.5`, `1 234.5`). Commas are decimal separators (`1,5`, `1.234,5`) with `'dpcomma'` or, with a note, when no number in the table has a decimal point and either some number can only be read so (`1,5`, `0,123`) or the file is delimited by semicolons or pipes, where `15,278` is 15.278. A Unicode minus is a minus, `(12)` is −12, a trailing `%` is dropped, and a flag after the value (`12.3 p`, as in Eurostat tables) or a trailing `*` is ignored. Any other text is a missing value; the number of such cells is reported (`info.nonnumeric`).

## Examples

Run the following line once before choosing a numbered example. All
files ship with the MATLAB toolbox and the GNU Octave package. The
examples read the original files without changing them. The output below
is from MATLAB R2026b. In GNU Octave 11.3 the result is a struct of
columns, and dates are serial day numbers (`datenum`).

```matlab
E = fullfile(fileparts(which('panelimport')), 'examples');
```

### 1. A Wide Excel Sheet

Grunfeld's investment data cover 10 firms from 1935 through 1954.
Each year has its own column in the workbook. The importer stacks the
20 years for each firm and names the new value column `invest`.

```matlab
T = panelimport(fullfile(E, 'grunfeld.xlsx'), 'generate', 'invest', 'float', true);
if isstruct(T)
    disp(T.invest(1:3))
else
    head(T, 3)
end
class(T.invest)
```

```
(wide table, header in row 1: 10 unit(s), 20 yearly period(s) 1935-1954, 1 variable(s), 200 observations)
    unit    year    invest
    ____    ____    ______
     1      1935    317.6 
     1      1936    391.8 
     1      1937    410.6 
ans =
    'single'
```

### 2. Decimal Commas, a Title and a Note

A semicolon-delimited file with a title, decimal commas, a missing-value code and a note below the data:

```matlab
T = panelimport(fullfile(E, 'gdp.csv'), 'dpcomma', true)
```

```
(wide table, header in row 2: 2 unit(s), 3 quarterly period(s) 2020q1-2020q3, 1 variable(s), 6 observations)
T =
  6×3 table
       unit         quarter      value
    ___________    __________    _____
    {'Austria'}    2020-01-01     -2.4
    {'Austria'}    2020-04-01    -11.8
    {'Austria'}    2020-07-01     11.3
    {'Czechia'}    2020-01-01     -3.1
    {'Czechia'}    2020-04-01     -8.9
    {'Czechia'}    2020-07-01      NaN
```

The header is in row 2 because Stata (and `panelimport`) leave out the empty line below the title. Without `'dpcomma'` the commas are detected, with the note `note: commas were read as decimal separators (no cell has a decimal point)`; with `'tstring', true` the quarters are `2020-Q1`, `2020-Q2`, `2020-Q3`.

### 3. A Header of Two Rows

Years over quarters, the years in merged cells:

```matlab
T = panelimport(fullfile(E, 'quarters.xlsx'))
```

```
(wide table, header in row 1: 2 unit(s), 6 quarterly period(s) 2020q1-2021q2, 1 variable(s), 12 observations)
T =
  12×3 table
      unit        quarter      value
    _________    __________    _____
    {'North'}    2020-01-01      1  
    {'North'}    2020-04-01      2  
    {'North'}    2020-07-01      3  
    {'North'}    2020-10-01      4  
    {'North'}    2021-01-01      5  
    {'North'}    2021-04-01      6  
    {'South'}    2020-01-01      7  
    {'South'}    2020-04-01      8  
    {'South'}    2020-07-01      9  
    {'South'}    2020-10-01     10  
    {'South'}    2021-01-01     11  
    {'South'}    2021-04-01     12  
```

### 4. A Long Table of Daily Data

`sp500.csv` holds the columns `date`, `open` and `close` of Stata's example dataset `sp500` (`sysuse sp500` and `export delimited date open close using sp500.csv` in Stata):

```matlab
[T, info] = panelimport(fullfile(E, 'sp500.csv'));
if isstruct(T)
    disp([T.open(1:3) T.close(1:3)])
else
    head(T, 3)
end
info
```

```
(long table, header in row 1: 1 unit(s), 248 daily period(s) 02jan2001-31dec2001, 2 variable(s), 248 observations)
       date        open     close 
    __________    ______    ______
    2001-01-02    1320.3    1283.3
    2001-01-03    1283.3    1347.6
    2001-01-04    1347.6    1333.3
info = 
  struct with fields:

             N: 248
           N_g: 1
             T: 248
        header: 1
    nonnumeric: 0
    duplicates: 0
         first: '02jan2001'
          last: '31dec2001'
          freq: 'daily'
        layout: 'long'
       varlist: 'open close'
       timevar: 'date'
      panelvar: ''
          keep: ''
      encoding: 'utf-8'
     delimiter: ','
     variables: {'date'  'open'  'close'}
        labels: {''  'open'  'close'}
         notes: {'(long table, header in row 1: 1 unit(s), 248 daily period(s) 02jan2001-31dec2001, 2 variable(s), 248 observations)'}
```

### 5. The IMF World Economic Outlook

The layout of the WEO database: tab-delimited text with an `.xls` extension, as the WEO exports.

One variable `value`; the units are `weocountrycode`, `iso` and `weosubjectcode`, and the constant column "Estimates Start After" is kept:

```matlab
T = panelimport(fullfile(E, 'weo.xls'))
```

```
note: weo.xls is a text file; it is read as delimited
(wide table, header in row 1: 4 unit(s), 2 yearly period(s) 2020-2021, 1 variable(s), 8 observations)
T =
  8×6 table
    weocountrycode      iso      weosubjectcode    estimatesstartafter    year    value
    ______________    _______    ______________    ___________________    ____    _____
         935          {'CZE'}    {'LUR'      }            2021            2020     2.6 
         935          {'CZE'}    {'LUR'      }            2021            2021     2.8 
         935          {'CZE'}    {'NGDP_RPCH'}            2021            2020    -5.5 
         935          {'CZE'}    {'NGDP_RPCH'}            2021            2021     3.5 
         936          {'SVK'}    {'LUR'      }            2021            2020     6.7 
         936          {'SVK'}    {'LUR'      }            2021            2021     NaN 
         936          {'SVK'}    {'NGDP_RPCH'}            2021            2020    -3.3 
         936          {'SVK'}    {'NGDP_RPCH'}            2021            2021     4.9 
```

One variable per subject (`lur`, `ngdp_rpch`), labeled by the descriptor and the units; the unit is the ISO code:

```matlab
[T, info] = panelimport(fullfile(E, 'weo.xls'), 'panel', 'iso', 'keep', 'country', ...
    'series', 'weosubjectcode', 'labels', 'subjectdescriptor units')
disp(info.labels(:))
```

```
note: weo.xls is a text file; it is read as delimited
(wide table, header in row 1: 2 unit(s), 2 yearly period(s) 2020-2021, 2 variable(s), 4 observations)
T =
  4×5 table
     unit            country          year    lur    ngdp_rpch
    _______    ___________________    ____    ___    _________
    {'CZE'}    {'Czech Republic' }    2020    2.6      -5.5   
    {'CZE'}    {'Czech Republic' }    2021    2.8       3.5   
    {'SVK'}    {'Slovak Republic'}    2020    6.7      -3.3   
    {'SVK'}    {'Slovak Republic'}    2021    NaN       4.9   
ans =
  5×1 cell array
    {'ISO'                                                    }
    {'Country'                                                }
    {0×0 char                                                 }
    {'Unemployment rate; Percent of total labor force'        }
    {'Gross domestic product, constant prices; Percent change'}
```

In Stata, `encode unit, generate(id)` and `xtset id year` follow; in MATLAB, `findgroups(T.unit)` gives the numeric identifier.

### 6. Selecting and Renaming Units

```matlab
[T, info] = panelimport(fullfile(E, 'weo.xls'), 'regex', 'CZE|SVK', ...
    'encode', 'Czechia|Slovakia', 'panel', 'iso', 'series', 'weosubjectcode')
```

```
note: weo.xls is a text file; it is read as delimited
(wide table, header in row 1: 2 unit(s), 2 yearly period(s) 2020-2021, 2 variable(s), 4 observations)
T =
  4×4 table
        unit        year    lur    ngdp_rpch
    ____________    ____    ___    _________
    {'Czechia' }    2020    2.6      -5.5   
    {'Czechia' }    2021    2.8       3.5   
    {'Slovakia'}    2020    6.7      -3.3   
    {'Slovakia'}    2021    NaN       4.9   
info = 
  struct with fields:

             N: 4
           N_g: 2
             T: 2
        header: 1
    nonnumeric: 0
    duplicates: 0
         first: '2020'
          last: '2021'
          freq: 'yearly'
        layout: 'wide'
       varlist: 'lur ngdp_rpch'
       timevar: 'year'
      panelvar: 'unit'
          keep: ''
      encoding: 'utf-8'
     delimiter: 'tab'
     variables: {'unit'  'year'  'lur'  'ngdp_rpch'}
        labels: {'ISO'  ''  ''  ''}
         notes: {1×2 cell}
```

Stata saves the result with `saving(weo.dta, replace)`; in MATLAB, `writetable(T, 'weo.csv')` or `save weo T`.

### 7. Reported Totals and Daily Observations

Store X reports both daily sales and an annual total. Store Y reports
only daily sales. Adding every row would double X's sales. Request years
and specify how to combine observations for stores without a total.

```matlab
[T, info] = panelimport(fullfile(E, 'sales.csv'), 'timevar', 'obs', ...
    'tfrequency', 'Y', 'aggregate', 'sum');
assert(isequal(T.sales(:), [5; 11]) && info.duplicates == 1)
disp([T.year T.sales])
```

```text
        2024           5
        2024          11
```

X's reported total takes precedence. Y's two daily rows become one
annual observation, so `duplicates` counts one extra row. The importer
makes the choice separately for each unit and period. For a stock rather
than a flow, check the order of the rows and consider taking the last value.

### 8. Checking an Excel Range

Take the first two firms and the first two years from the Grunfeld
workbook. Include the header and the firm identifier in the selection.

```matlab
[T, info] = panelimport(fullfile(E, 'grunfeld.xlsx'), ...
    'cellrange', 'A1:C3', 'generate', 'invest');
assert(info.header == 1 && info.N_g == 2 && info.T == 2 && info.N == 4)
disp([T.year T.invest])
```

The first firm invested 317.6 in 1935 and 391.8 in 1936; the second
invested 209.9 and 355.3. The four rows are sorted by firm, then year.

For a table occupying `D5:F8`, `:F8` starts at D5. The first header row
then refers to worksheet row 5. The physical column letters remain D
through F. Formatting alone does not extend the populated rectangle.
Starting at A1 gives code 198. Selecting only the header gives 2000.
A populated time column without recognized periods gives 459; check
the range before changing the date mask.

### 9. Checking for Missing Observations

One quarter for Czechia contains `n/a`. Count the rows before and after
using `noempty` to distinguish a missing observation from a zero.

```matlab
f = fullfile(E, 'gdp.csv');
A = panelimport(f, 'dpcomma', true);
B = panelimport(f, 'dpcomma', true, 'noempty', true);
assert(numel(A.value) == 6 && sum(isnan(A.value)) == 1)
assert(numel(B.value) == 5 && ~any(isnan(B.value)))
```

The default keeps all six rows. With `noempty`, Austria still has three
quarters, but Czechia has only two. The resulting panel is unbalanced.

## User Reference

```matlab
[T, info] = panelimport(file, Name, Value, ...)
[T, info] = panelimport(file, options)        % options: a struct
```

**Arguments**

- `file` : *char or string*<br>
  The file: an Excel workbook (`.xls`, `.xlsx`, `.xlsm`), delimited text or a Stata dataset (`.dta`).

**Name-value options** (names are not case-sensitive; defaults in brackets)

| Option | Value | Meaning |
|---|---|---|
| `'type'` | `'excel'`, `'delimited'`, `'dta'` [from the extension] | how the file is read |
| `'sheet'` | name or number [the first sheet with periods] | the sheet of a workbook |
| `'cellrange'` | e.g. `'A3:D5'` | a range within the sheet; `'B2'` starts there and `':D5'` ends at D5. Excel coordinates refer to the original sheet. If the used range is `C5:E8`, `C5`, `:E8` and `C5:E8` all select that range, with header row 1 if the header is at C5. An explicit start above or to the left of the used range gives error 198. |
| `'encoding'` | e.g. `'utf-8'`, `'latin1'`, `'utf-16le'`, `'windows-1250'` [detected] | encoding of delimited text |
| `'delimiter'` | `','`, `';'`, `'\|'`, `'tab'`, ... [detected] | delimiter of delimited text |
| `'preformat'` | function handle | `G = f(G)` on the grid of strings (a cell array) before it is parsed |
| `'postformat'` | function handle | `T = f(T)` on the result |
| `'panel'` | columns | the identifiers of the units |
| `'keep'` | columns | other identifiers kept as variables |
| `'series'` | one column | a column whose values name the series (one variable each) |
| `'labels'` | columns | columns whose values label the variables of `'series'` |
| `'regex'` | regular expression | keeps the rows whose identifiers match |
| `'encode'` | `'name1\|name2\|...'` | replaces the identifiers matched by the alternatives of `'regex'` |
| `'timevar'` | one column | the time column of a long table |
| `'tformat'` | mask, e.g. `'YQ'`, `'DMY'`, `'YM'` | reads the periods with a mask |
| `'tfrequency'` | `'Y'`, `'H'`, `'Q'`, `'M'`, `'W'`, `'D'` [the most frequent one] | the frequency |
| `'tstring'` | true/false [false] | the periods as labels (`2020-Q1`) |
| `'generate'` | name [`'value'`; no prefix with `'series'`] | the value variable, or a prefix |
| `'float'` | true/false [false] | values in single precision |
| `'ignore'` | characters | characters removed from the values |
| `'percent'` | true/false [false] | values divided by 100 |
| `'dpcomma'` | true/false [false] | decimal commas |
| `'missing'` | codes (text or cell array) | further codes of missing values |
| `'noempty'` | true/false [false] | drops rows without any value |
| `'aggregate'` | `'mean'`, `'sum'`, `'first'`, `'last'`, `'min'`, `'max'` | combines repeated rows of a long table |
| `'tostring'` | true/false [false] | keeps the values as text |
| `'quiet'` | true/false [false] | no notes and no summary line |
| `'output'` | `'table'`, `'struct'` [`'table'` in MATLAB, `'struct'` in Octave] | the type of `T` |

*Columns* are given as one text of names separated by blanks (`'subjectdescriptor units'`) or as a cell or string array (`{'Subject Descriptor', 'Units'}`): the names that `panelimport` makes from the header (lower case, without blanks and punctuation, e.g. `weosubjectcode`; leading digits dropped, `1 AUD` gives `aud`), the original header text (in a cell array if it has blanks), Excel letters (`A`, `B`, ...) or `v1`, `v2`, ... (the position in the file).

**Outputs**

- `T` : *table* (MATLAB) or *struct of column vectors* (`'output', 'struct'`; the default in GNU Octave), in Stata's order of variables and rows. Identifiers are doubles when all of them are numbers without leading zeros, else cell arrays of text; values are doubles (`single` with `'float'`, text with `'tostring'`); the time variable is a whole-number year, or a `datetime` (MATLAB) or `datenum` (Octave) with the first day of the period, or the day; Stata's week *w* of year *y* starts on 1 January + 7(*w* − 1). The variable labels (the original header text, or the labels of `'series'`) are in `T.Properties.VariableDescriptions` and in `info.labels`.
- `info` : *struct* with the [stored results](#stored-results).

### Options in Stata and the Other Versions

The options have the same names in all versions (as arguments in R, Python and Julia); Stata's options that run commands become functions.

| Stata (`xtimportu`) | MATLAB/Octave (`mpanelimport`) | R (`rpanelimport`), Python (`pypanelimport`), Julia (`PanelImport.jl`) |
|---|---|---|
| `excel`, `delimited`, `use` | `'type'`, `'excel'` / `'delimited'` / `'dta'` | `type = "excel"` / `"delimited"` / `"dta"` |
| `sheet()`, `cellrange()` | `'sheet'`, `'cellrange'` | `sheet`, `cellrange` |
| `encoding()`, `delimiters()` | `'encoding'`, `'delimiter'` | `encoding`, `delimiter` |
| `preformat(commands)` | `'preformat'`, `@(G) ...` | `preformat` (a function) |
| `postformat(commands)` | `'postformat'`, `@(T) ...` | `postformat` (a function) |
| `panelvar()`, `keep()`, `series()`, `labels()` | `'panel'`, `'keep'`, `'series'`, `'labels'` | `panel`, `keep`, `series`, `labels` |
| `regex()`, `encode()` | `'regex'`, `'encode'` | `regex`, `encode` |
| `timevar()`, `tformat()`, `tfrequency()`, `tstring` | `'timevar'`, `'tformat'`, `'tfrequency'`, `'tstring'` | `timevar`, `tformat`, `tfrequency`, `tstring` |
| `generate()`, `float`, `ignore()`, `percent`, `dpcomma` | `'generate'`, `'float'`, `'ignore'`, `'percent'`, `'dpcomma'` | `generate`, `float`, `ignore`, `percent`, `dpcomma` |
| `missing()`, `noempty`, `aggregate()`, `tostring` | `'missing'`, `'noempty'`, `'aggregate'`, `'tostring'` | `missing`, `noempty`, `aggregate`, `tostring` |
| `clear`, `export()`, `saving()` | the output `T` (`writetable`, `save`) | the returned data frame |
| `r()` | the output `info` | attribute/attrs/metadata `panelimport` |
| (quietly) | `'quiet'` | `quiet` |

### Stored Results

| Field | Meaning |
|---|---|
| `N`, `N_g`, `T` | numbers of observations, units and periods |
| `header` | header row in the selected grid (0 if absent); skip empty lines in delimited text and count an Excel range from the first selected row |
| `nonnumeric` | number of non-numeric cells set to missing |
| `duplicates` | number of repeated rows left out (or combined by `'aggregate'`) |
| `first`, `last` | the first and last periods, as Stata displays them (`2019`, `2020h1`, `1947q1`, `2023m1`, `2020w5`, `01jan2020`) |
| `freq` | `yearly`, `half-yearly`, `quarterly`, `monthly`, `weekly` or `daily` |
| `layout` | `wide` or `long` |
| `varlist`, `timevar`, `panelvar`, `keep` | the value variables, the time variable, the identifiers of the units and the other identifiers (names separated by blanks) |
| `encoding`, `delimiter` | the detected encoding and delimiter of delimited text (empty when given, and for Excel and Stata files) |
| `variables`, `labels`, `notes` | the names and labels of the variables of `T`, and the notes (cell arrays) |

## Warnings and Troubleshooting

`panelimport` raises an error with the identifier `panelimport:r<rc>`, where `rc` is the return code of `xtimportu`, and Stata's message, which ends with ` (r(<rc>))`, e.g. `worksheet Not present not found (r(601))`:

- `no time periods found in the header or in a column` (`panelimport:r459`): the periods are not recognized; use `'tformat'`, or `'preformat'` to bring them to a known form;
- `no time periods found in the time column` (`r459`): no cell of the column of `'timevar'` is a period; use `'tformat'`, e.g. `'YMD'` for `20240229` or `1963/07/23`;
- `no ... periods in the header` or `in the time column` (`r459`): no period of the frequency of `'tfrequency'`;
- `weekly periods cannot be converted to ... periods` (`r459`): weeks cannot be converted to years, half years, quarters or months, nor days to weeks;
- `more than 4 columns for 2020; use preformat() to drop totals` (`r198`): a year repeated more often than the periods of `'tfrequency'`, e.g. quarters and an annual total under the same year;
- `no data rows below the header` (`r2000`): no numbers under the periods; `no data found` (`r2000`): an empty file;
- `no rows match regex()` (`r2000`);
- `no value columns next to the time column` (`r459`): a long table without numbers; `no columns besides the time column` (`r2000`);
- `... is an HTML or XML file, not a table` (`r610`): the download returned a web page or an XML message (e.g. SDMX-ML) instead of a table;
- `panelvar(): column ... not found` (`r111`): see the names of the columns in the [User Reference](#user-reference);
- `series() requires a wide table` (`r198`); `aggregate() must be mean, sum, first, last, min or max`, `option aggregate() may not be combined with tostring` and `options float, ignore(), percent and dpcomma may not be combined with tostring` (`r198`);
- `... could not be read as an Excel workbook` (`r603`): a corrupt `.xlsx` or `.xls` file; `worksheet ... not found` (`r601`);
- `unknown option ...`, `options must be name-value pairs` (`r198`) and `file ... not found` (`r601`); an error raised by a `'preformat'` or `'postformat'` function is `r198`.

The notes report the columns of other frequencies, repeated periods and rows left out and the number of non-numeric cells, which may point to a missing `'dpcomma'` or `'missing'`; they are printed (unless `'quiet'`) and returned in `info.notes`.

| Symptom | Cause | What to do |
|---|---|---|
| the header or the time column is not the intended one | another row has more periods | `'preformat', @(G) G(4:end, :)`, `'cellrange'`, `'timevar'`, `'tformat'` or `'tfrequency'` |
| many non-numeric cells | decimal commas or unknown codes | `'dpcomma', true` or `'missing'` |
| `column ... not found` for a header with blanks | a text is split at blanks | pass a cell array: `{'Country Name'}` |
| identifiers are numbers | all of them are numbers | `'postformat'` or convert them afterward |
| "These package root folders are on the MATLAB path, but the associated packages are not installed" (R2026b) | `addpath` of a copy of the source, whose folder has `resources/mpackage.json` | harmless; install `mpanelimport.mltbx` or use `mpminstall`, or `warning('off', 'MATLAB:mpath:uninstalledPackagesOnPath')` |
| a workbook is not read in GNU Octave | a feature that the readers of the package do not know (e.g. an encrypted or BIFF5 workbook) | save it as `.xlsx` or CSV |

## Limitations

- **One table per call.** Several tables stacked in one sheet are read as one, with the header of the first; `'cellrange'` or `'preformat'` selects one of them. Several sheets or files are combined in MATLAB (`[T1; T2]`, `outerjoin`).
- **Ambiguous labels.** A header such as `2000/01` is read as a month (January 2000) unless the whole header is made of fiscal years; a number between 1600 and 2299 in the header is a year.
- **Times of day.** Clock times are not periods; dates with a time keep the date.
- **Excel number formats.** `readcell` does not report the format of a cell: date cells are written as `01jan2020` (Stata writes them in the format of the cell, e.g. `1/1/1991`), which gives the same periods; numbers have 16 significant digits, as in Stata, but `readcell` may return a few numbers one unit in the last place apart from the file (8 of 15,949 cells of the World Bank workbook of the tests), far below the tolerance of the comparison.
- **Masks.** `'tformat'` reads the masks `D`, `M`, `Y` (with `19Y`/`20Y` for two-digit years), `W`, `Q` and `H` in the order given, with month names or numbers and with digits without separators (`20200131`); Stata's `date()` accepts more forms.
- **Stata datasets.** Formats 113–115 and 117–119 are read (no value labels); custom `%td` formats are written in the default form (`01jan2020`). The other subcommands of Stata's `import` (`sas`, `spss`, `dbase`, ...) have no counterpart: read the file in MATLAB and pass the grid through `'preformat'`, or save it as CSV.
- **Regular expressions** of `'regex'` and `'encode'` use the syntax of `regexp` (MATLAB) or PCRE (Octave) instead of ICU (Stata).

## MATLAB-Specific Differences

- **Output.** A table in MATLAB (labels in `VariableDescriptions`), a scalar struct of column vectors in GNU Octave or with `'output', 'struct'` (labels in `info.labels`). In a MATLAB struct, a name that is not a MATLAB identifier (`země`, `_x`) is made valid with `matlab.lang.makeValidName`; `info.variables` keeps Stata's name. Octave accepts such field names.
- **Time variable.** Years are whole-number doubles; the other periods are `datetime` values in MATLAB and `datenum` values in Octave (the first day of the period); `'tstring', true` gives Stata's labels of version 1.
- **Values.** `'float', true` returns `single` (Stata rounds to `float` and stores it); missing values are `NaN` and empty text.
- **Labels** keep the whole header text; Stata cuts them at 80 characters.
- **Excel.** MATLAB uses `readcell`; GNU Octave (and MATLAB without `readcell`) uses the readers of the package for `.xlsx`/`.xlsm` (Office Open XML: shared strings, inline strings, cached formula values, number formats for dates) and `.xls` (BIFF8 in a compound file: SST, LABELSST, LABEL, NUMBER, RK, MULRK, FORMULA, BOOLERR). A workbook whose extension does not match its content (an `.xlsx` saved as `.xls`) is read by its content.
- **preformat/postformat** are functions, not Stata commands: `'preformat'` receives the grid as a cell array of text (the rows and columns of the file) and returns it; the variables `A`, `B`, ... or `v1`, `v2`, ... of Stata are the columns of that grid.
- **Notes.** Stata prints nothing for the attempts on the sheets it skips and, inside its loop over sheets, not even for the sheet it reads; `panelimport` prints the notes of the sheet it reads.
- **Unicode.** Text is UTF-16 in MATLAB and UTF-8 in Octave; letters in names are recognized with `isstrprop` in MATLAB and `\p{L}` in Octave.

## Tests and Parity with Stata

The reference is the result of `xtimportu` 2.0.2 in Stata on 97 cases: 73 files (World Bank, IMF WEO, FRED, Eurostat, OECD, ECB, BIS, BoE, CNB, EIA, Fed, ILO, ONS, OWID, synthetic files with encodings, delimiters, quoted line breaks, decimal commas, two-row and merged headers, positional periods, totals, fiscal years, weeks, HTML and XML decoys, Excel dates and a Stata dataset), eight of which end in an error in Stata. Every case agrees with Stata — the stored results, the names, types and labels of the variables (the first 80 characters of the labels, Stata's limit) and every cell (numbers within a relative 10⁻¹⁰), or the error, whose message must end with Stata's return code, ` (r(<rc>))`. Four further batteries, 867 cases of options on the same files, 251 cases of an independent test (corrupt workbooks, quoted line breaks, mixed frequencies, weeks, impossible dates, the WEO of 2026, copies of the files under other names), 218 cases from a second independent test and 244 cases from a third, agree with Stata too (1,677 in total):

| Platform | 97 cases | 867 cases | 251 cases | 218 cases | 244 cases |
|---|---|---|---|---|---|
| MATLAB R2026b (macOS arm64) | 97 of 97 | 867 of 867 | 251 of 251 | 218 of 218 | 244 of 244 |
| MATLAB R2025b Update 7 | 97 of 97 | 867 of 867 | 251 of 251 | 218 of 218 | 244 of 244 |
| GNU Octave 11.3 | 97 of 97 | 867 of 867 | 251 of 251 | 218 of 218 | 244 of 244 |

A sixth battery adds 286 cases, including Excel sheets with formatted but empty margins. All 1,963 cases agree with Stata. An independent audit checked 215 additional cases and found no discrepancies across the six runtimes.

The grids of strings of the readers were also compared with those of Stata's `import delimited` and `import excel, allstring`: they are identical for all 59 delimited files and, for the 17 sheets of the workbooks, apart from the display of date cells and the last digit of 8 numbers (see [Limitations](#limitations)).

The package ships 92 of the cases (75 of the first battery, those with inputs up to 25 KB, and 17 of the independent test) with Stata's results in `tests/data`. The UTF-16BE file without a byte-order mark is shipped as `utf16be_nobom.tab` rather than `.txt`, because MATLAB converts `.txt` files to UTF-8 when it packages a toolbox; the case is read as delimited text either way.

```matlab
cd tests
test_mpanelimport   % 104 checks in MATLAB, 103 in Octave (no table there)
test_cases          % 92 of 92 cases agree with Stata
```

## Other Versions

The same command, with the same rules and the same examples, exists for:

- **Stata**: [xtimportu](https://github.com/econcz/stata-xtimportu) 2.0.2 (SSC: `ssc install xtimportu`);
- **R**: [rpanelimport](https://github.com/econcz/rpanelimport) (data frames);
- **Python**: [pypanelimport](https://github.com/econcz/pypanelimport) (pandas);
- **Julia**: [PanelImport.jl](https://github.com/econcz/PanelImport.jl) (DataFrames.jl).

## What's New in 2.0.4

Version 2.0.4 has a new cover image (`resources/mpanelimport.png`, with a small copy for GNU Octave in `doc/mpanelimport.png`). The code and the results are unchanged.

### Version 2.0.2

- Long tables use the header before filtering by frequency. A named `timevar` can be below row 20. The last matching header before the data wins, even if the name moves to another column. A data value cannot supply the name.
- A reported year, half year, quarter, or month takes precedence over daily observations for that unit and period. Days still contribute where no total is reported.
- Populated cells determine the worksheet bounds. Formatting alone does not extend them. Column letters refer to the original worksheet, and header rows are counted from the selected grid. For example, if the data occupy `C5:E8`, then `C5`, `:E8`, and `C5:E8` select the same range. Invalid, reversed, or out-of-bounds ranges give error 198.
- Quoted fields preserve CR, LF, and CR LF exactly, even in the same cell.
- A time column without recognizable periods and unsupported conversions from weeks give error 459. A blank selection inside a table or a header without observations gives error 2000.
- Error messages end in the Stata return code, for example ` (r(601))` for a missing worksheet. A damaged workbook gives error 603.
- MATLAB and GNU Octave retain full variable labels. Stata limits labels to 80 characters.

### Version 2.0.0

The first version: a port of the Stata command `xtimportu` 2.0.0 (a complete redesign of version 1 in Mata). The file is read as a grid of strings, and the header, the time column, the identifiers, the data rows and the values are found in it; wide tables need no transposition; the WEO exports (UTF-16 text with an `.xls` extension) and delimited text in any common encoding and delimiter are read directly; periods are read from their labels at all frequencies, from two-row headers and from Excel dates; long tables, several identifiers, series, labels, missing-value codes, aggregation and SDMX and Eurostat files are supported; the results of `r()` are returned in `info`. See [CHANGELOG.md](CHANGELOG.md).

## Citing

If you use mpanelimport in your work, please cite

> Bolotov, I. (2026). mpanelimport: Import of time series and panel data from non-trivial spreadsheets and text files for MATLAB and GNU Octave (version 2.0.4) [MATLAB package]. https://github.com/econcz/mpanelimport

and the Stata command:

> Bolotov, I. (2020). XTIMPORTU: Stata module to import monthly, quarterly, half-yearly, or yearly time series and panel data as panelvar timevar valuevar from a supported file format to memory or a file. Statistical Software Components S458880, Boston College Department of Economics. https://ideas.repec.org/c/boc/bocode/s458880.html

```bibtex
@software{mpanelimport,
  author  = {Bolotov, Ilya},
  title   = {mpanelimport: Import of Time Series and Panel Data from Non-Trivial Files for MATLAB and GNU Octave},
  year    = {2026},
  version = {2.0.4},
  url     = {https://github.com/econcz/mpanelimport}
}
```

## Acknowledgments

The preparation of versions 2.0.0, 2.0.2 and 2.0.4 — code, tests and documentation — was assisted by Claude (Anthropic), an AI assistant.

## License

MIT License — see the [LICENSE](LICENSE) file.
