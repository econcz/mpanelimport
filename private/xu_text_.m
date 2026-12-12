function varargout = xu_text_(op, varargin)
% XU_TEXT_ Text helpers of panelimport that behave alike in MATLAB (text
%   in UTF-16 code units) and GNU Octave (text in UTF-8 bytes):
%   xu_text_('ws')          the Unicode white space of ICU's \s, for a
%                           character class of a regular expression
%   xu_text_('trim', s)     Stata's ustrtrim(): leading and trailing
%                           Unicode white space removed (text or cell)
%   xu_text_('sub', s, n)   Stata's usubstr(s, 1, n): the first n
%                           characters
%   xu_text_('len', s)      the number of characters (Stata's ustrlen)
%   xu_text_('char', cp)    the character of the code point cp
%   xu_text_('real', s)     Stata's real(): a number, or NaN (cell or text)
%   xu_text_('octave')      true in GNU Octave
switch op
    case 'ws'
        varargout{1} = ws_();
    case 'trim'
        W = ws_();
        varargout{1} = regexprep(varargin{1}, ['^[', W, ']+|[', W, ']+$'], '');
    case 'sub'
        s = varargin{1}; n = varargin{2};
        if ~octave_() || all(s < 128)
            varargout{1} = s(1:min(end, n));
        else
            c = regexp(s, '.', 'match');
            varargout{1} = [c{1:min(end, n)}];
            if isempty(varargout{1}), varargout{1} = ''; end
        end
    case 'len'
        s = varargin{1};
        if ~octave_() || all(s < 128)
            varargout{1} = numel(s);
        else
            varargout{1} = numel(regexp(s, '.', 'match'));
        end
    case 'char'
        varargout{1} = uchar_(varargin{1});
    case 'real'
        varargout{1} = real_(varargin{1});
    case 'octave'
        varargout{1} = octave_();
    otherwise
        error('panelimport:internal', 'unknown operation %s', op);
end
end

function W = ws_()
W = ['\s\x{0085}\x{00A0}\x{1680}\x{2000}-\x{200A}\x{2028}\x{2029}', ...
    '\x{202F}\x{205F}\x{3000}'];
end

function t = octave_()
persistent o
if isempty(o)
    o = exist('OCTAVE_VERSION', 'builtin') ~= 0;
end
t = o;
end

function c = uchar_(cp)
if ~octave_()
    c = char(cp);
    return
end
% UTF-8 bytes of a code point (Octave keeps text in UTF-8)
if cp < 128
    b = cp;
elseif cp < 2048
    b = [192 + floor(cp / 64), 128 + mod(cp, 64)];
elseif cp < 65536
    b = [224 + floor(cp / 4096), 128 + mod(floor(cp / 64), 64), ...
        128 + mod(cp, 64)];
else
    b = [240 + floor(cp / 262144), 128 + mod(floor(cp / 4096), 64), ...
        128 + mod(floor(cp / 64), 64), 128 + mod(cp, 64)];
end
c = char(b);
end

% Stata's real(): blanks around the number are allowed, the exponent may be
% written with d or D, and values beyond the largest double are missing
function x = real_(s)
one = ischar(s);
if one, s = {s}; end
x = nan(size(s));
ok = ~cellfun('isempty', regexp(s, ...
    '^ *[+-]?(?:\d+\.?\d*|\.\d+)(?:[eEdD][+-]?\d+)? *$', 'once'));
if any(ok(:))
    t = regexprep(s(ok), '[dD]', 'e');
    x(ok) = str2double(t);
end
x(abs(x) > 8.988465674311579e+307) = NaN;
end
