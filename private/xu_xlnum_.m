function s = xu_xlnum_(x)
% XU_XLNUM_ A number of an Excel cell as text, as Stata's import excel,
%   allstring writes it: 16 significant digits without trailing zeros and
%   without a leading zero (.1, -8.699999999999999, 8999.021000000001),
%   and 12 significant digits with an exponent below 1e-5 or from 1e16 on
%   (1.00000000000e+16, -1.23400000000e-06).
if x == 0
    s = '0';
    return
end
e = sprintf('%.15e', x);
E = str2double(e(find(e == 'e', 1) + 1:end));
if E < -5 || E >= 16
    s = sprintf('%.11e', x);
    return
end
s = sprintf('%.*f', max(0, 15 - E), x);
if any(s == '.')
    s = regexprep(s, '0+$', '');
    s = regexprep(s, '\.$', '');
end
s = regexprep(s, '^(-?)0\.', '$1.');
end
