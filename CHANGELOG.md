# Changelog

All notable changes to this project are documented in this file. The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).


## [2.0.4] – 2026-12-28

The code and the results are unchanged. The preparation of version 2.0.4 was assisted by Claude (Anthropic), an AI assistant.

### Changed

- A new cover image with a symbol and the name of the package: `resources/mpanelimport.png` for the README, the `.mltbx` and File Exchange and `doc/mpanelimport.png` (small) for GNU Octave. It replaces `resources/screenshot.png`, and `resources/extensions.json` names it for the Add-On Manager of MATLAB.

## [2.0.2] – 2026-12-13

The port of `xtimportu` 2.0.2, which corrects errors found by an independent test of the five language versions. The preparation of version 2.0.2 was assisted by Claude (Anthropic), an AI assistant.

### Fixed

- Long tables use the header before filtering by frequency. A named `timevar` can be below row 20. The last matching header before the data wins, even if the name moves to another column. A data value cannot supply the name.
- A reported year, half year, quarter, or month takes precedence over daily observations for that unit and period. Days still contribute where no total is reported.
- Populated cells determine the worksheet bounds. Formatting alone does not extend them. Column letters refer to the original worksheet, and header rows are counted from the selected grid. For example, if the data occupy `C5:E8`, then `C5`, `:E8`, and `C5:E8` select the same range. Invalid, reversed, or out-of-bounds ranges give error 198.
- A time column without any period (e.g. text, or compact dates such as `20240229` or `1963/07/23` without `'tformat'`) stops with `no time periods found in the time column` (`panelimport:r459`) before the frequency is selected.
- In the ONS reference file, the header is now row 8 for every frequency selection.
- Requests to convert weeks to years, half years, quarters or months give a clear error (459).
- Quoted fields preserve CR, LF, and CR LF exactly, even in the same cell.
- Every error carries Stata's return code: the identifier `panelimport:r<rc>` and a message that ends with ` (r(<rc>))`. A corrupt `.xlsx` or `.xls` file is `r(603)` (`... could not be read as an Excel workbook`) instead of an error of `readcell` (MATLAB) or an index error (GNU Octave); a worksheet that does not exist is `r(601)` (`worksheet ... not found`); an error of a `'preformat'` or `'postformat'` function is `r(198)`.

### Changed

- Variable labels are kept whole, as before; Stata cuts them at 80 characters (a documented difference).
- `tests/test_mpanelimport.m` has 104 checks in MATLAB (103 in GNU Octave), with regression tests for the fixes above, a wide table with a single period of `'tfrequency'` and a file with a header but no data rows (`r(2000)`); `tests/test_cases.m` has 92 reference cases of Stata (17 new ones from the independent test) and checks the end of the error messages.

## [2.0.0] – 2026-12-12

The first release: the MATLAB and GNU Octave version of the Stata command `xtimportu` 2.0.0, ported function by function from its Mata code, shared with rpanelimport (R), pypanelimport (Python) and PanelImport.jl (Julia). The preparation of version 2.0.0 — code, tests and documentation — was assisted by Claude (Anthropic), an AI assistant.

### Added

- `panelimport(file, Name, Value, ...)`: the file as a grid of strings; the header with the periods (wide tables, also two-row headers of years over sub-periods and merged years) or the time column (long tables); the identifiers, the data rows and the values; the panel of units, a time variable (`year`, `halfyear`, `quarter`, `month`, `week` or `date`) and one or more value variables, sorted by the units and the time variable.
- The period parser of `xtimportu`: years (also estimates and fiscal years), half years, quarters (also Roman numerals), months (numbers and names), weeks and days in many forms; the day-month order; days that are first or last days of months as months, quarters, half years or years; `tformat` masks and `tfrequency`.
- Wide tables: periods of other frequencies (totals) and repeated periods left out, positional periods with `tfrequency`, titles, notes, footers and repeated headers left out, the identifiers joined in the first column of Eurostat TSV files split at the commas.
- Long tables: value and identifier columns, conversion of higher frequencies with `tfrequency` and `aggregate` (`mean`, `sum`, `first`, `last`, `min`, `max`), the attributes of SDMX files (whole numbers constant within units) kept as identifiers.
- Units, `panel`, `keep`, `series`, `labels`, `regex`, `encode`, `timevar`, `generate`, `float`, `ignore`, `percent`, `dpcomma` (also detected), `missing`, `noempty`, `tostring`, `tstring`, `sheet`, `cellrange`, `encoding`, `delimiter`, `preformat` and `postformat` (functions), `quiet` and `output`.
- Readers: delimited text in base MATLAB/Octave (encoding and delimiter detection as in `xtimportu`, quoting as Stata's `bindquote(strict)` with a loose fallback, empty lines left out); Excel with `readcell` in MATLAB and with readers of the package for `.xlsx`/`.xlsm` and binary `.xls` (BIFF8) in GNU Octave; Stata datasets of formats 113–115 and 117–119; HTML and XML files rejected.
- The stored results of `xtimportu` (`N`, `N_g`, `T`, `header`, `nonnumeric`, `duplicates`, `first`, `last`, `freq`, `layout`, `varlist`, `timevar`, `panelvar`, `keep`, `encoding`, `delimiter`) and the names, labels and notes in the second output; Stata's errors with the identifiers `panelimport:r<rc>`.
- `tests/test_mpanelimport.m` (63 checks in MATLAB, 62 in GNU Octave) and `tests/test_cases.m` with 75 reference cases of Stata (inputs and results in `tests/data`). On all 97 reference cases, MATLAB R2026b, R2025b and GNU Octave 11.3 agree with Stata.
- Help text and README with the examples of the Stata help and their output.
- The MATLAB package definition `resources/mpackage.json` (name, version, identifier, release compatibility: R2019b or later) and a cover image `resources/screenshot.png`. The GitHub release carries `mpanelimport.mltbx` with the File Exchange metadata: tags, the cover image and the supported releases.
