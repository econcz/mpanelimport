function varargout = xu_time_(op, varargin)
% XU_TIME_ Stata's dates and periods (%t values) for panelimport:
%   xu_time_('mdy', m, d, y)    Stata's mdy(): days since 1 Jan 1960, or
%                               NaN if there is no such day
%   [y, m, d] = xu_time_('ymd', t)   year, month and day of the days t
%   xu_time_('fmt', t, F)       Stata's display of t in %ty, %th, %tq,
%                               %tm, %tw or %td (2020, 2020h1, 2020q1,
%                               2020m1, 2020w5, 01jan2020) for the
%                               frequency F (1, 2, 4, 12, 52 or 365)
%   xu_time_('label', t, F)     the label of tstring: 2020, 2020-H1,
%                               2020-Q1, 2020-M1, 2020-W5, 2020-01-31
%   [y, m, d] = xu_time_('first', t, F)   the first day of the periods t
%                               (Stata's week w of year y starts on
%                               1 Jan + 7(w - 1))
switch op
    case 'mdy'
        varargout{1} = mdy_(varargin{:});
    case 'ymd'
        [varargout{1:3}] = ymd_(varargin{1});
    case 'fmt'
        varargout{1} = fmt_(varargin{1}, varargin{2});
    case 'label'
        varargout{1} = label_(varargin{1}, varargin{2});
    case 'first'
        [varargout{1:3}] = first_(varargin{1}, varargin{2});
    otherwise
        error('panelimport:internal', 'unknown operation %s', op);
end
end

function d0 = d0_()
persistent d
if isempty(d)
    d = datenum(1960, 1, 1);
end
d0 = d;
end

function t = mdy_(m, d, y)
t = NaN;
if any(isnan([m, d, y])) || m ~= fix(m) || d ~= fix(d) || y ~= fix(y) ...
        || m < 1 || m > 12 || d < 1 || y < 100 || y > 9999
    return
end
dim = [31 28 31 30 31 30 31 31 30 31 30 31];
if mod(y, 4) == 0 && (mod(y, 100) ~= 0 || mod(y, 400) == 0)
    dim(2) = 29;
end
if d > dim(m)
    return
end
t = datenum(y, m, d) - d0_();
end

function [y, m, d] = ymd_(t)
t = t(:);
if isempty(t)
    y = zeros(0, 1); m = y; d = y;
    return
end
v = datevec(t + d0_());
y = v(:, 1); m = v(:, 2); d = v(:, 3);
end

function [y, m, d] = first_(t, F)
t = t(:);
switch F
    case 1
        y = t; m = ones(size(t)); d = m;
    case {2, 4, 12}
        y = floor(t / F) + 1960;
        m = mod(t, F) * (12 / F) + 1;
        d = ones(size(t));
    case 52
        y = floor(t / 52) + 1960;
        [y, m, d] = ymd_(datenum(y, 1, 1) - d0_() + 7 * mod(t, 52));
    otherwise
        [y, m, d] = ymd_(t);
end
end

function s = fmt_(t, F)
M = {'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', ...
    'oct', 'nov', 'dec'};
switch F
    case 1
        s = sprintf('%d', t);
    case 2
        s = sprintf('%dh%d', floor(t / 2) + 1960, mod(t, 2) + 1);
    case 4
        s = sprintf('%dq%d', floor(t / 4) + 1960, mod(t, 4) + 1);
    case 12
        s = sprintf('%dm%d', floor(t / 12) + 1960, mod(t, 12) + 1);
    case 52
        s = sprintf('%dw%d', floor(t / 52) + 1960, mod(t, 52) + 1);
    otherwise
        [y, m, d] = ymd_(t);
        s = sprintf('%02d%s%04d', d, M{m}, y);
end
end

function s = label_(t, F)
switch F
    case 1
        s = sprintf('%d', t);
    case 2
        s = sprintf('%d-H%d', floor(t / 2) + 1960, mod(t, 2) + 1);
    case 4
        s = sprintf('%d-Q%d', floor(t / 4) + 1960, mod(t, 4) + 1);
    case 12
        s = sprintf('%d-M%d', floor(t / 12) + 1960, mod(t, 12) + 1);
    case 52
        s = sprintf('%d-W%d', floor(t / 52) + 1960, mod(t, 52) + 1);
    otherwise
        [y, m, d] = ymd_(t);
        s = sprintf('%04d-%02d-%02d', y, m, d);
end
end
