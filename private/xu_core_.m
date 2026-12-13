function R = xu_core_(G, vn, hdr, o)
% XU_CORE_ The parser of panelimport: the port of _xu_main() of Stata's
%   xtimportu 2.0.4 and of the Mata functions it calls.
%   R = xu_core_(G, vn, hdr, o): G is the grid of strings (a cell array),
%   vn the names of its columns (Excel letters, v1, v2, ... or the names
%   of a Stata dataset), hdr 1 if the first row of G holds the names
%   (Stata datasets), o the options (see panelimport.m). R is a struct
%   with the fields
%     cols    struct array of the output columns (name, data, isstr,
%             label, istime); data are doubles or cell arrays of text, and
%             the time column holds Stata's %t values (or text)
%     sortby  names of the variables the result is sorted by
%     info    the stored results of xtimportu (N, N_g, T, header, ...)
%     F       the frequency (1, 2, 4, 12, 52 or 365)
%     dc      true if commas were read as decimal separators
%   Errors are raised with the identifier panelimport:r<rc>, where rc is
%   the return code of xtimportu (111, 198, 459, 2000, ...). The notes are
%   added to o.notes (a containers.Map, numbered from 1); o.cache holds
%   the periods already read.

    R = main_(G, vn, hdr, o);
end

% ------------------------------------------------------------------------
% main
% ------------------------------------------------------------------------
function R = main_(G, vn, hdr, o)
    mask = o.tformat;
    F    = freq_(o.tfrequency);
    gen  = o.generate;
    tos  = o.tostring;
    vn = vn(:)';
    if hdr
        G = [vn; G];
    end
    G = trim_(G);
    if isempty(G)
        err_(2000, 'no data found');
    end
    nz = ~cellfun('isempty', G);
    rr = find(any(nz, 2));
    if isempty(rr)
        err_(2000, 'no data found');
    end
    cc = find(any(nz, 1));
    G  = G(rr, cc);
    vn = vn(cc);
    [G, vn, cc] = esplit_(G, vn, cc, o);
    o.dc = dcscan_(G, o);
    [Rn, C] = size(G);
    % wide: a header row (or two) with periods; long: a column of periods
    best = 0; h = 0; two = 0;
    Ph = nan(C, 2);
    if isempty(o.timevar)
        nr = min(Rn, 100);
        for r = 1:nr
            P = perv_(G(r, :)', mask, F, o);
            cnt = ndist_(P);
            if cnt > best
                best = cnt; h = r; two = 0; Ph = P;
            end
            if r < Rn && isempty(mask)
                P2 = hdr2_(G(r, :), G(r + 1, :), mask);
                cnt = ndist_(P2(~(P2(:, 2) <= 1), :));
                if cnt >= 2 && ndist_(P2) > best
                    best = ndist_(P2); h = r; two = 1; Ph = P2;
                end
            end
        end
    end
    lc = 0; tcol = 0;
    nl = min(Rn, 500);
    named = 0;
    if ~isempty(o.timevar)
        if ~isempty(o.series)
            err_(198, 'series() requires a wide table');
        end
        hd = repmat({''}, 1, C);
        tn0 = name_(strjoin(o.timevar, ' '), '-');
        % Last matching heading before the first observation, across columns.
        for r = 1:Rn
            if nnz(~cellfun('isempty', G(r, :))) < 2, continue; end
            P = perv_(G(r, :)', mask, 365, o);
            if any(~isnan(P(:, 2))), break; end
            for j = 1:C
                if strcmp(name_(G{r, j}, ''), tn0)
                    named = r;
                    hd(:) = {''};
                    hd{j} = G{r, j};
                    break
                end
            end
        end
        kv = cols_(o.timevar, vn, hd, vn, cc, 'timevar()');
        if numel(kv) ~= 1
            err_(198, 'timevar(): one column required');
        end
        tcol = kv(1);
        if isempty(hd{tcol}), named = 0; end
    else
        for j = 1:C
            P = perv_(G(1:nl, j), mask, F, o);
            k = sum(~isnan(P(:, 2)));
            if k >= 2 && k >= sum(~cellfun('isempty', G(1:nl, j))) / 2
                cnt = ndist_(P);
                if cnt > lc
                    lc = cnt; tcol = j;
                end
            end
        end
    end
    wide = isempty(o.timevar) && best >= 2 && best >= lc;
    if ~wide && ~tcol
        err_(459, 'no time periods found in the header or in a column');
    end
    if wide
        R = wide_(G, vn, cc, rr, hdr, h, two, Ph, F, gen, tos, o);
    else
        R = long_(G, vn, cc, rr, hdr, tcol, named, F, gen, tos, o);
    end
    R.dc = o.dc;
end

function R = wide_(G, vn, cc, rr, hdr, h, two, Ph, F, gen, tos, o)
    [Rn, C] = size(G);
    nonnum = 0; dup = 0;
    d0 = h + 1 + two;
    if d0 > Rn
        err_(2000, 'no data rows below the header');
    end
    Dr = (d0:Rn)';
    % positional periods: years repeated (or merged) and tfrequency()
    if ~isnan(F) && F > 1 && F < 52 && ~any(Ph(:, 2) == F)
        k = 0;
        for c = 1:C
            if Ph(c, 2) == 1
                k = c;
            elseif k && isempty(G{h, c})
                if any(~isnan(num_(G(Dr, c), o)))
                    Ph(c, :) = [Ph(k, 1), 1];
                end
            elseif ~isempty(G{h, c})
                k = 0;
            end
        end
        pc = find(Ph(:, 2) == 1)';
        if numel(pc) > numel(unique(Ph(pc, 1)))
            tt = Ph(pc, 1)';
            i = 1;
            for j = 1:numel(pc)
                if j > 1
                    if tt(j) == tt(j - 1) && pc(j) == pc(j - 1) + 1
                        i = i + 1;
                    else
                        i = 1;
                    end
                end
                if i > F
                    err_(198, sprintf(['more than %s columns for %s; use ' ...
                        'preformat() to drop totals'], g_(F), g_(tt(j))));
                end
                Ph(pc(j), :) = [mk_(tt(j), F, i), F];
            end
        end
    end
    pc = find(~isnan(Ph(:, 2)))';
    if isnan(F)
        F = mode_(Ph(pc, 2));
    end
    sel = pc(Ph(pc, 2)' == F);
    if isempty(sel)
        err_(459, sprintf('no %s periods in the header', fadj_(F)));
    end
    if numel(sel) < numel(pc)
        note_(o, sprintf(['note: %d column(s) of other frequencies ' ...
            '(e.g. totals) left out'], numel(pc) - numel(sel)));
    end
    % one column per period, in time order
    ord = sel(1);
    for j = 2:numel(sel)
        if ~any(Ph(ord, 1) == Ph(sel(j), 1))
            ord = [ord, sel(j)]; %#ok<AGROW>
        end
    end
    if numel(ord) < numel(sel)
        note_(o, sprintf('note: %d column(s) with a repeated period left out', ...
            numel(sel) - numel(ord)));
    end
    sel = ord;
    [~, ot] = sort(Ph(sel, 1));
    sel = sel(ot');
    tt = Ph(sel, 1)';
    nT = numel(sel);
    % data rows: values (or missing codes) under the periods
    X = nan(numel(Dr), nT);
    M = false(numel(Dr), nT);
    for j = 1:nT
        [X(:, j), M(:, j)] = num_(G(Dr, sel(j)), o);
    end
    ok = any(~isnan(X) | M, 2);
    hrow = repmat(G(h, sel), numel(Dr), 1);
    ok = ok & (sum(strcmp(G(Dr, sel), hrow), 2) < nT / 2);
    if two
        hrow = repmat(G(h + 1, sel), numel(Dr), 1);
        ok = ok & (sum(strcmp(G(Dr, sel), hrow), 2) < nT / 2);
    end
    Dr = Dr(ok); X = X(ok, :); M = M(ok, :);
    if isempty(Dr)
        err_(2000, 'no data rows below the header');
    end
    Xs = G(Dr, sel);
    if ~tos
        nonnum = sum(sum(isnan(X) & ~cellfun('isempty', Xs) & ~M));
    end
    % identifiers
    ic = zeros(1, 0);
    for c = 1:C
        if isnan(Ph(c, 2)) && any(~cellfun('isempty', G(Dr, c)))
            ic = [ic, c]; %#ok<AGROW>
        end
    end
    hd = repmat({''}, 1, numel(ic));
    nm = repmat({''}, 1, numel(ic));
    for j = 1:numel(ic)
        hd{j} = G{h, ic(j)};
        if isempty(hd{j}) && two
            hd{j} = G{h + 1, ic(j)};
        end
        r = h - 1;
        while r >= max(1, h - 3) && isempty(hd{j})
            hd{j} = G{r, ic(j)};
            r = r - 1;
        end
        nm{j} = name_(hd{j}, sprintf('v%d', cc(ic(j))));
    end
    nm = dedup_(nm, {});
    lt = vn(ic);
    S  = G(Dr, ic);
    cn = cc(ic);
    % series(), panelvar(), keep()
    sc = 0;
    if ~isempty(o.series)
        kv = cols_(o.series, nm, hd, lt, cn, 'series()');
        if numel(kv) ~= 1
            err_(198, 'series(): one column required');
        end
        sc = kv(1);
    end
    all_ = 1:numel(ic);
    if ~isempty(o.panel)
        pcol = cols_(o.panel, nm, hd, lt, cn, 'panelvar()');
        pcol = pcol(pcol ~= sc);
    else
        pcol = all_(all_ ~= sc);
    end
    % regex() and encode(): panel (and series) columns, or all ids
    if ~isempty(o.regex)
        if ~isempty(o.panel)
            if sc, kv = [pcol, sc]; else, kv = pcol; end
        else
            kv = all_;
        end
        keep = regex_(S(:, kv), o);
        if ~isempty(o.encode)
            for j = 1:numel(kv)
                S(:, kv(j)) = encode_(S(:, kv(j)), o);
            end
        end
        Dr = Dr(keep); X = X(keep, :); Xs = Xs(keep, :); S = S(keep, :);
        if isempty(Dr)
            err_(2000, 'no rows match regex()');
        end
    end
    if sc
        sv = S(:, sc);
    else
        sv = repmat({''}, numel(Dr), 1);
    end
    kcol = zeros(1, 0);
    if isempty(o.panel) && ~isempty(pcol)
        kv = pcol(varies_(S(:, pcol)));
        if isempty(kv), kv = pcol(1); end
        % constant identifiers (e.g. the unit of a Eurostat table) kept
        if isempty(o.keep)
            kcol = pcol(~ismember(pcol, kv));
        end
        pcol = kv(1:prefix_(S(:, kv), sv));
    end
    if ~isempty(o.keep)
        kcol = cols_(o.keep, nm, hd, lt, cn, 'keep()');
        kcol = kcol(~ismember(kcol, [pcol, sc]));
    end
    % the panel: units x periods (x series)
    if ~isempty(pcol)
        key = key_(S(:, pcol));
    else
        key = arrayfun(@(i) sprintf('%d', i), (1:numel(Dr))', ...
            'UniformOutput', false);
    end
    [u, ng] = group_(key);
    if sc
        [s, ns] = group_(sv);
    else
        s = ones(numel(Dr), 1); ns = 1;
    end
    N = ng * nT;
    V = nan(N, ns);
    if tos, Vs = repmat({''}, N, ns); end
    Fl = false(N, ns);
    rep = zeros(ng, 1); srep = zeros(ns, 1);
    for i = 1:numel(Dr)
        if ~rep(u(i)), rep(u(i)) = i; end
        if ~srep(s(i)), srep(s(i)) = i; end
        base = (u(i) - 1) * nT + (1:nT)';
        if Fl(base(1), s(i))
            dup = dup + 1;
            continue
        end
        if tos
            Vs(base, s(i)) = Xs(i, :)';
        else
            V(base, s(i)) = X(i, :)';
        end
        Fl(base, s(i)) = true;
    end
    if dup
        note_(o, sprintf('note: %d repeated row(s) left out', dup));
    end
    % names
    if numel(pcol) <= 1
        pnm = {'unit'};
    else
        pnm = nm(pcol);
    end
    knm = nm(kcol);
    tn  = fname_(F);
    if sc
        vnames = cell(1, ns);
        for j = 1:ns
            vnames{j} = usub_([gen, name_(sv{srep(j)}, sprintf('v%d', j))], 32);
        end
    elseif ~isempty(gen)
        vnames = {gen};
    else
        vnames = {'value'};
    end
    tk = dedup_([pnm, knm, {tn}, vnames], {});
    n1 = numel(pnm); nk = numel(knm);
    % the dataset
    idx = (1:N)';
    uu  = ceil(idx / nT);
    tv  = tt(mod(idx - 1, nT) + 1)';
    cols = struct('name', {}, 'data', {}, 'isstr', {}, 'label', {}, ...
        'istime', {}, 'isvalue', {});
    if ~isempty(pcol)
        for j = 1:n1
            cols(end + 1) = addstr_(tk{j}, S(rep(uu), pcol(j)), ...
                hd{pcol(j)}, true); %#ok<AGROW>
        end
    else
        cols(end + 1) = addstr_(tk{1}, arrayfun(@(i) sprintf('%d', i), uu, ...
            'UniformOutput', false), '', true);
    end
    for j = 1:nk
        cols(end + 1) = addstr_(tk{n1 + j}, S(rep(uu), kcol(j)), ...
            hd{kcol(j)}, true); %#ok<AGROW>
    end
    cols(end + 1) = addtime_(tk{n1 + nk + 1}, tv, F, o);
    for j = 1:ns
        lab = label_(S, srep(j), o.labels, nm, hd, lt, cn);
        if tos
            cols(end + 1) = addstr_(tk{n1 + nk + 1 + j}, Vs(:, j), lab, ...
                false); %#ok<AGROW>
        else
            cols(end + 1) = addnum_(tk{n1 + nk + 1 + j}, V(:, j), lab, o); %#ok<AGROW>
        end
    end
    R = finish_(cols, tk(1:n1), tk(n1 + 1:n1 + nk), tk{n1 + nk + 1}, ...
        tk(n1 + nk + 2:end), 'wide', rr(h) - hdr, F, ng, nT, nonnum, ...
        dup, tv, o);
end

function R = long_(G, vn, cc, rr, hdr, tcol, named, F, gen, tos, o)
    C = size(G, 2);
    nonnum = 0;
    if ~isempty(o.series)
        err_(198, 'series() requires a wide table');
    end
    % Ignore dates in titles above a named header.
    times = G(:, tcol);
    if named, times(1:named) = {''}; end
    [P, daily] = perv_(times, o.tformat, F, o);
    % the header: the row above the first period of any frequency, or the
    % row of the name of timevar() above it
    Dr = find(~isnan(P(:, 2)));
    if isempty(Dr)
        err_(459, 'no time periods found in the time column');
    end
    h = Dr(1) - 1;
    if named, h = named; end
    if ~isnan(F) && F <= 12 && ~any(P(:, 2) == F)
        P = down_(P, F);
    end
    if isnan(F)
        F = mode_(P(:, 2));
    end
    if ~isnan(F)
        Dr = find(P(:, 2) == F);
    else
        Dr = zeros(0, 1);
    end
    if isempty(Dr)
        f = P(~isnan(P(:, 2)), 2);
        if ~isnan(F) && F <= 12 && any(f > 12)
            err_(459, sprintf('%s periods cannot be converted to %s periods', ...
                fadj_(max(f)), fadj_(F)));
        end
        err_(459, sprintf('no %s periods in the time column', fadj_(F)));
    end
    nper = sum(~isnan(P(:, 2)));
    if numel(Dr) < nper
        note_(o, sprintf('note: %d row(s) of other frequencies left out', ...
            nper - numel(Dr)));
    end
    ic = zeros(1, 0);
    for c = 1:C
        if c ~= tcol && any(~cellfun('isempty', G(Dr, c)))
            ic = [ic, c]; %#ok<AGROW>
        end
    end
    if isempty(ic)
        err_(2000, 'no columns besides the time column');
    end
    hd = repmat({''}, 1, numel(ic));
    nm = repmat({''}, 1, numel(ic));
    for j = 1:numel(ic)
        if h, hd{j} = G{h, ic(j)}; end
        nm{j} = name_(hd{j}, sprintf('v%d', cc(ic(j))));
    end
    nm = dedup_(nm, {});
    lt = vn(ic);
    cn = cc(ic);
    S  = G(Dr, ic);
    tv = P(Dr, 1);
    % numeric columns (values) and text columns
    isnum = false(1, numel(ic));
    X = nan(numel(Dr), numel(ic));
    for j = 1:numel(ic)
        [X(:, j), miss] = num_(S(:, j), o);
        ne = ~cellfun('isempty', S(:, j)) & ~miss;
        isnum(j) = sum(~isnan(X(:, j))) >= max(1, sum(ne) / 2);
        if isnum(j) && ~tos
            nonnum = nonnum + sum(isnan(X(:, j)) & ne);
        end
    end
    all_ = 1:numel(ic);
    if ~isempty(o.panel)
        pcol = cols_(o.panel, nm, hd, lt, cn, 'panelvar()');
    else
        pcol = all_(~isnum);
    end
    if ~isempty(o.regex) && ~isempty(pcol)
        keep = regex_(S(:, pcol), o);
        if ~isempty(o.encode)
            for j = 1:numel(pcol)
                S(:, pcol(j)) = encode_(S(:, pcol(j)), o);
            end
        end
        Dr = Dr(keep); S = S(keep, :); X = X(keep, :); tv = tv(keep);
        if isempty(Dr)
            err_(2000, 'no rows match regex()');
        end
    end
    if isempty(o.panel) && ~isempty(pcol)
        kv = pcol(varies_(S(:, pcol)));
        if isempty(kv), kv = pcol(1); end
        pcol = kv(1:prefix_(S(:, kv), arrayfun(@g_, tv, ...
            'UniformOutput', false)));
    end
    % one row per unit and period (aggregate() combines repeated rows)
    if ~isempty(pcol)
        key = key_(S(:, pcol));
    else
        key = repmat({''}, numel(Dr), 1);
    end
    tstr = arrayfun(@(t) sprintf('%.0f', t), tv, 'UniformOutput', false);
    [u, ng] = group_(strcat(key, {char(31)}, tstr));
    % A reported period takes precedence over converted days for this key.
    if F <= 12 && any(daily(Dr)) && ~all(daily(Dr))
        reported = false(ng, 1);
        reported(u(~daily(Dr))) = true;
        keep = ~daily(Dr) | ~reported(u);
        Dr = Dr(keep); S = S(keep, :); X = X(keep, :);
        tv = tv(keep); u = u(keep);
    end
    rep = zeros(ng, 1);
    for i = 1:numel(Dr)
        if ~rep(u(i)), rep(u(i)) = i; end
    end
    dup = numel(Dr) - ng;
    agg = o.aggregate;
    if dup && ~isempty(agg)
        X(rep, :) = agg_(X, u, ng, agg);
        note_(o, sprintf(['note: %d repeated row(s) combined by ' ...
            'aggregate(%s)'], dup, agg));
    elseif dup
        note_(o, sprintf(['note: %d repeated row(s) left out; ' ...
            'aggregate() combines them'], dup));
    end
    rep = sort(rep);
    S  = S(rep, :);
    X  = X(rep, :);
    tv = tv(rep);
    N  = numel(rep);
    kcol = all_(~ismember(all_, pcol) & ~isnum);
    idx  = all_(isnum & ~ismember(all_, pcol));
    if isempty(idx)
        err_(459, 'no value columns next to the time column');
    end
    % whole numbers constant within the units next to varying values (e.g.
    % the decimals or the unit multiplier of SDMX files) are attributes
    if numel(idx) > 1 && N > 2
        if ~isempty(pcol)
            s = group_(key_(S(:, pcol)));
        else
            s = ones(N, 1);
        end
        kv = false(1, numel(idx));
        for j = 1:numel(idx)
            kv(j) = fixed_(X(:, idx(j)), s);
        end
        if any(kv) && any(~kv)
            note_(o, sprintf(['note: %d column(s) of whole numbers ' ...
                'constant within the units kept as identifiers'], sum(kv)));
            kcol = sort([kcol, idx(kv)]);
            idx  = idx(~kv);
        end
    end
    if numel(pcol) == 1
        pnm = {'unit'};
    else
        pnm = nm(pcol);
    end
    knm = nm(kcol);
    vnames = nm(idx);
    if ~isempty(gen) && ~isempty(idx)
        if numel(idx) == 1
            vnames = {gen};
        else
            vnames = cellfun(@(v) usub_([gen, v], 32), vnames, ...
                'UniformOutput', false);
        end
    end
    tn = fname_(F);
    tk = dedup_([pnm, knm, {tn}, vnames], {});
    n1 = numel(pnm); nk = numel(knm);
    cols = struct('name', {}, 'data', {}, 'isstr', {}, 'label', {}, ...
        'istime', {}, 'isvalue', {});
    for j = 1:n1
        cols(end + 1) = addstr_(tk{j}, S(:, pcol(j)), hd{pcol(j)}, true); %#ok<AGROW>
    end
    for j = 1:nk
        cols(end + 1) = addstr_(tk{n1 + j}, S(:, kcol(j)), hd{kcol(j)}, ...
            true); %#ok<AGROW>
    end
    cols(end + 1) = addtime_(tk{n1 + nk + 1}, tv, F, o);
    for j = 1:numel(idx)
        if tos
            cols(end + 1) = addstr_(tk{n1 + nk + 1 + j}, S(:, idx(j)), ...
                hd{idx(j)}, false); %#ok<AGROW>
        else
            cols(end + 1) = addnum_(tk{n1 + nk + 1 + j}, X(:, idx(j)), ...
                hd{idx(j)}, o); %#ok<AGROW>
        end
    end
    [~, nT] = group_(arrayfun(@(t) sprintf('%.0f', t), tv, ...
        'UniformOutput', false));
    if ~isempty(pcol)
        [~, ng] = group_(key_(S(:, pcol)));
    else
        ng = 1;
    end
    if h, hrow = rr(h) - hdr; else, hrow = 0; end
    R = finish_(cols, tk(1:n1), tk(n1 + 1:n1 + nk), tk{n1 + nk + 1}, ...
        tk(n1 + nk + 2:end), 'long', hrow, F, ng, nT, nonnum, dup, tv, o);
end

function R = finish_(cols, pv, kv, tv, vv, lay, hrow, F, ng, nT, nonnum, ...
    dup, tnum, o)
    if o.noempty && ~isempty(vv)
        n = numel(tnum);
        all_ = true(n, 1);
        names = {cols.name};
        for j = 1:numel(vv)
            c = cols(strcmp(names, vv{j}));
            if c.isstr
                all_ = all_ & cellfun('isempty', c.data);
            else
                all_ = all_ & isnan(c.data);
            end
        end
        if any(all_)
            note_(o, sprintf('note: %d observation(s) without values dropped', ...
                sum(all_)));
            for j = 1:numel(cols)
                cols(j).data = cols(j).data(~all_);
            end
            tnum = tnum(~all_);
        end
    end
    N = numel(tnum);
    info.N = N;
    info.N_g = ng;
    info.T = nT;
    info.header = hrow;
    info.nonnumeric = nonnum;
    info.duplicates = dup;
    if N
        info.first = tfmt_(min(tnum), F);
        info.last  = tfmt_(max(tnum), F);
    else
        info.first = '';
        info.last  = '';
    end
    info.freq = fadj_(F);
    info.layout = lay;
    info.varlist = strjoin(vv, ' ');
    info.timevar = tv;
    info.panelvar = strjoin(pv, ' ');
    info.keep = strjoin(kv, ' ');
    info.encoding = o.enc;
    info.delimiter = o.dlm;
    R.cols = cols;
    R.sortby = [pv, {tv}];
    R.tnum = tnum(:);                   % time order, also with tstring
    R.info = info;
    R.F = F;
    msg = sprintf('(%s table', lay);
    if hrow
        msg = [msg, sprintf(', header in row %d', hrow)];
    end
    msg = [msg, sprintf(': %d unit(s), %d %s period(s)', ng, nT, fadj_(F))];
    if N
        msg = [msg, sprintf(' %s-%s', info.first, info.last)];
    end
    msg = [msg, sprintf(', %d variable(s), %d observations)', numel(vv), N)];
    note_(o, msg);
    if nonnum
        note_(o, sprintf('note: %d cell(s) not numeric, set to missing', ...
            nonnum));
    end
end

% ------------------------------------------------------------------------
% output columns
% ------------------------------------------------------------------------
function c = addstr_(n, s, lab, auto)
    s = s(:);
    c = struct('name', n, 'data', {s}, 'isstr', true, 'label', lab, ...
        'istime', false, 'isvalue', ~auto);
    t = s(~cellfun('isempty', s));
    if auto && ~isempty(t)
        x = strtoreal_(t);
        if ~any(isnan(x)) && ~any(match_(t, '^0\d'))
            c.data = strtoreal_(s);
            c.isstr = false;
        end
    end
end

function c = addnum_(n, x, lab, o)
    if o.float
        x = double(single(x));
    end
    c = struct('name', n, 'data', {x(:)}, 'isstr', false, 'label', lab, ...
        'istime', false, 'isvalue', true);
end

function c = addtime_(n, t, F, o)
    t = t(:);
    if o.tstring
        s = cell(numel(t), 1);
        for i = 1:numel(t)
            s{i} = tlab_(t(i), F);
        end
        c = struct('name', n, 'data', {s}, 'isstr', true, 'label', '', ...
            'istime', true, 'isvalue', false);
    else
        c = struct('name', n, 'data', {t}, 'isstr', false, 'label', '', ...
            'istime', true, 'isvalue', false);
    end
end

function l = label_(S, i, spec, nm, hd, lt, cn)
    l = '';
    if isempty(spec), return; end
    k = cols_(spec, nm, hd, lt, cn, 'labels()');
    for j = 1:numel(k)
        if ~isempty(S{i, k(j)})
            if ~isempty(l), l = [l, '; ']; end %#ok<AGROW>
            l = [l, S{i, k(j)}]; %#ok<AGROW>
        end
    end
end

% ------------------------------------------------------------------------
% time periods
% ------------------------------------------------------------------------
function m = mon_(s)
    M = {'january', 'february', 'march', 'april', 'may', 'june', 'july', ...
        'august', 'september', 'october', 'november', 'december'};
    m = 0;
    if strcmp(s, 'sept'), m = 9; return; end
    if numel(s) < 3, return; end
    for i = 1:12
        if strncmp(M{i}, s, numel(s))
            m = i;
            return
        end
    end
end

function r = roman_(s)
    r = find(strcmp(s, {'i', 'ii', 'iii', 'iv'}));
    if isempty(r), r = NaN; end
end

function t = mk_(y, f, k)
    t = NaN;
    if isnan(y) || isnan(k), return; end
    switch f
        case 1
            t = y;
        case 2
            if k >= 1 && k <= 2, t = (y - 1960) * 2 + k - 1; end
        case 4
            if k >= 1 && k <= 4, t = (y - 1960) * 4 + k - 1; end
        case 12
            if k >= 1 && k <= 12, t = (y - 1960) * 12 + k - 1; end
        case 52
            if k >= 1 && k <= 52, t = (y - 1960) * 52 + k - 1; end
    end
end

function F = freq_(s)
    t = lower(trim_(s));
    if isempty(t), F = NaN; return; end
    switch t(1)
        case {'y', 'a'}, F = 1;
        case {'h', 's'}, F = 2;
        case 'q',        F = 4;
        case 'm',        F = 12;
        case 'w',        F = 52;
        case 'd',        F = 365;
        otherwise
            err_(198, 'tfrequency() must be Y, H, Q, M, W or D');
    end
end

function n = fname_(f)
    switch f
        case 1,  n = 'year';
        case 2,  n = 'halfyear';
        case 4,  n = 'quarter';
        case 12, n = 'month';
        case 52, n = 'week';
        otherwise, n = 'date';
    end
end

function n = fadj_(f)
    if isempty(f) || isnan(f), n = 'daily'; return; end
    switch f
        case 1,  n = 'yearly';
        case 2,  n = 'half-yearly';
        case 4,  n = 'quarterly';
        case 12, n = 'monthly';
        case 52, n = 'weekly';
        otherwise, n = 'daily';
    end
end

function P = mask_(s, mask)
    % Stata's date(), weekly(), monthly(), quarterly(), halfyearly() and
    % yearly() with a mask, as xu_tmask_ reads them
    M = upper(mask);
    if any(M == 'D')
        t = xu_tmask_(s, mask, 365); P = [t, 365];
    elseif any(M == 'W')
        t = xu_tmask_(s, mask, 52);  P = [t, 52];
    elseif any(M == 'M')
        t = xu_tmask_(s, mask, 12);  P = [t, 12];
    elseif any(M == 'Q')
        t = xu_tmask_(s, mask, 4);   P = [t, 4];
    elseif any(M == 'H')
        t = xu_tmask_(s, mask, 2);   P = [t, 2];
    else
        t = xu_tmask_(s, mask, 1);   P = [t, 1];
    end
    if isnan(t), P = [NaN, NaN]; end
end

% day-month order of a set of cells: 1 DMY, 2 MDY
function d = dmy_(s0)
    s = trim_(s0);
    m = match_(s, '^\d{1,2}[/.-]\d{1,2}[/.-]\d{4}');
    d = 2;
    if ~any(m), return; end
    s = s(m);
    a = zeros(numel(s), 1); b = a; dot = 0;
    for i = 1:numel(s)
        t = regexp(s{i}, '^(\d{1,2})([/.-])(\d{1,2})', 'tokens', 'once');
        a(i) = str2double(t{1});
        b(i) = str2double(t{3});
        dot = dot + strcmp(t{2}, '.');
    end
    if any(a > 12), d = 1; return; end
    if any(b > 12), d = 2; return; end
    % dots mean day first (31.12.2020), as in Europe
    if dot, d = 1; return; end
    % the order that makes every date the first of a month
    if all(a == 1) && ~all(b == 1), d = 1; return; end
    d = 2;
end

function P = per_(s0, dmy, mask)
    if ~isempty(mask)
        P = mask_(trim_(s0), mask);
        return
    end
    P = [NaN, NaN];
    s = lower(trim_(s0));
    if isempty(s) || isempty(regexp(s, '\d', 'once'))
        return
    end
    W = ws_();
    s = regexprep(s, ['[', W, ']+'], ' ');
    s = regexprep(s, ' ?(?:\*+|\([^)]*\)|\[[^\]]*\])$', '');
    Y  = '(1[6-9]\d\d|2[0-2]\d\d)';
    sp = ' ?[-/._]? ?';
    % years, possibly marked as estimates or forecasts: 2020, 2020e
    t = tok_(s, ['^', Y, '(?:\.0+)?(?: ?[epf])?$']);
    if ~isempty(t)
        P = [str2double(t{1}), 1]; return
    end
    % fiscal years 2013/14 and months 2020-01, 2020/1
    t = tok_(s, ['^', Y, ' ?[/-] ?(\d{1,2})$']);
    if ~isempty(t)
        y = str2double(t{1}); k = str2double(t{2});
        if (k > 12 || k == 0) && k == mod(y + 1, 100)
            P = [y, 1];
        elseif k >= 1 && k <= 12
            P = [mk_(y, 12, k), 12];
        end
        return
    end
    % half years
    t = tok_(s, ['^', Y, sp, '[hs]([12])$']);
    if ~isempty(t), P = [mk_(n_(t{1}), 2, n_(t{2})), 2]; return; end
    t = tok_(s, ['^[hs]([12])', sp, Y, '$']);
    if ~isempty(t), P = [mk_(n_(t{2}), 2, n_(t{1})), 2]; return; end
    t = tok_(s, ['^([12])[hs]', sp, Y, '$']);
    if ~isempty(t), P = [mk_(n_(t{2}), 2, n_(t{1})), 2]; return; end
    % quarters
    t = tok_(s, ['^', Y, sp, '[qkt]([1-4])$']);
    if ~isempty(t), P = [mk_(n_(t{1}), 4, n_(t{2})), 4]; return; end
    t = tok_(s, ['^[qkt]([1-4])', sp, Y, '$']);
    if ~isempty(t), P = [mk_(n_(t{2}), 4, n_(t{1})), 4]; return; end
    t = tok_(s, ['^([1-4])[qkt]', sp, Y, '$']);
    if ~isempty(t), P = [mk_(n_(t{2}), 4, n_(t{1})), 4]; return; end
    t = tok_(s, ['^', Y, sp, '([1-4])[qkt]$']);
    if ~isempty(t), P = [mk_(n_(t{1}), 4, n_(t{2})), 4]; return; end
    t = tok_(s, ['^(iv|iii|ii|i)', sp, Y, '$']);
    if ~isempty(t), P = [mk_(n_(t{2}), 4, roman_(t{1})), 4]; return; end
    t = tok_(s, ['^', Y, sp, '(iv|iii|ii|i)$']);
    if ~isempty(t), P = [mk_(n_(t{1}), 4, roman_(t{2})), 4]; return; end
    % weeks
    t = tok_(s, ['^', Y, sp, 'w(\d{1,2})$']);
    if ~isempty(t), P = okp_(mk_(n_(t{1}), 52, n_(t{2})), 52); return; end
    t = tok_(s, ['^w(\d{1,2})', sp, Y, '$']);
    if ~isempty(t), P = okp_(mk_(n_(t{2}), 52, n_(t{1})), 52); return; end
    % months
    t = tok_(s, ['^', Y, sp, 'm(\d{1,2})$']);
    if ~isempty(t), P = okp_(mk_(n_(t{1}), 12, n_(t{2})), 12); return; end
    t = tok_(s, ['^m(\d{1,2})', sp, Y, '$']);
    if ~isempty(t), P = okp_(mk_(n_(t{2}), 12, n_(t{1})), 12); return; end
    t = tok_(s, ['^(\d{1,2})[-/.]', Y, '$']);
    if ~isempty(t), P = okp_(mk_(n_(t{2}), 12, n_(t{1})), 12); return; end
    t = tok_(s, ['^([a-z]+)\.?', sp, '(\d{4}|\d\d)$']);
    if ~isempty(t)
        m = mon_(t{1});
        y = n_(t{2});
        if y < 100
            if y <= 50, y = y + 2000; else, y = y + 1900; end
        end
        if m, P = [mk_(y, 12, m), 12]; return; end
    end
    t = tok_(s, ['^', Y, sp, '([a-z]+)\.?$']);
    if ~isempty(t)
        m = mon_(t{2});
        if m, P = [mk_(n_(t{1}), 12, m), 12]; return; end
    end
    % days
    t = tok_(s, ['^', Y, '-(\d{1,2})-(\d{1,2})(?:[ t].*)?$']);
    if ~isempty(t)
        P = okp_(mdy_(n_(t{2}), n_(t{3}), n_(t{1})), 365); return
    end
    t = tok_(s, ['^(\d{1,2})([/.-])(\d{1,2})[/.-]', Y, '(?: .*)?$']);
    if ~isempty(t)
        a = n_(t{1}); b = n_(t{3}); y = n_(t{4});
        if dmy == 0
            if a > 12
                dmy = 1;
            elseif b > 12
                dmy = 2;
            elseif strcmp(t{2}, '.')
                dmy = 1;
            else
                dmy = 2;
            end
        end
        if dmy == 1
            d = mdy_(b, a, y);
        else
            d = mdy_(a, b, y);
        end
        P = okp_(d, 365); return
    end
    t = tok_(s, ['^(\d{1,2})[-/ ]?([a-z]+)\.?[-/ ]?', Y, '$']);
    if ~isempty(t)
        m = mon_(t{2});
        if m
            P = okp_(mdy_(m, n_(t{1}), n_(t{3})), 365); return
        end
    end
    t = tok_(s, ['^([a-z]+)\.? (\d{1,2}),? ', Y, '$']);
    if ~isempty(t)
        m = mon_(t{1});
        if m
            P = okp_(mdy_(m, n_(t{2}), n_(t{3})), 365); return
        end
    end
end

function P = okp_(t, f)
    if isnan(t), P = [NaN, NaN]; else, P = [t, f]; end
end

function x = n_(s)
    x = str2double(s);
end

function t = tok_(s, p)
    t = regexp(s, p, 'tokens', 'once');
end

% sub-period labels under a row of years: Q1, 1Q, I-IV, H1, S2, M01, Jan
function P = sub_(s0)
    P = [NaN, NaN];
    s = regexprep(lower(trim_(s0)), ['[', ws_(), '.]+'], '');
    if isempty(s), return; end
    t = tok_(s, '^[qkt]([1-4])$');
    if ~isempty(t), P = [4, n_(t{1})]; return; end
    t = tok_(s, '^([1-4])[qkt]$');
    if ~isempty(t), P = [4, n_(t{1})]; return; end
    if ~isempty(regexp(s, '^(?:iv|iii|ii|i)$', 'once'))
        P = [4, roman_(s)]; return
    end
    t = tok_(s, '^[hs]([12])$');
    if ~isempty(t), P = [2, n_(t{1})]; return; end
    t = tok_(s, '^([12])[hs]$');
    if ~isempty(t), P = [2, n_(t{1})]; return; end
    t = tok_(s, '^m(\d{1,2})$');
    if ~isempty(t)
        m = n_(t{1});
        if m >= 1 && m <= 12, P = [12, m]; end
        return
    end
    if ~isempty(regexp(s, '^[a-z]+$', 'once'))
        m = mon_(s);
        if m, P = [12, m]; end
    end
end

% days that are all first (or all last) days of months become months,
% quarters, half years or years; tfrequency() converts days directly
function P = days_(P, F, mask)
    i = find(P(:, 2) == 365);
    if isempty(i), return; end
    t = P(i, 1);
    [y, m, d] = ymd_(t);
    o1 = ones(numel(i), 1);
    if ~isnan(F) && F ~= 365
        if F == 1,  P(i, :) = [y, o1]; end
        if F == 2,  P(i, :) = [(y - 1960) * 2 + ceil(m / 6) - 1, 2 * o1]; end
        if F == 4,  P(i, :) = [(y - 1960) * 4 + ceil(m / 3) - 1, 4 * o1]; end
        if F == 12, P(i, :) = [(y - 1960) * 12 + m - 1, 12 * o1]; end
        return
    end
    if F == 365 || ~isempty(mask), return; end
    [~, ~, nx] = ymd_(t + 1);
    first = all(d == 1);
    last  = all(nx == 1);
    if ~first && ~last, return; end
    if first
        if all(m == 1)
            P(i, :) = [y, o1];
        elseif all(m == 1 | m == 7)
            P(i, :) = [(y - 1960) * 2 + ceil(m / 6) - 1, 2 * o1];
        elseif all(mod(m, 3) == 1)
            P(i, :) = [(y - 1960) * 4 + ceil(m / 3) - 1, 4 * o1];
        else
            P(i, :) = [(y - 1960) * 12 + m - 1, 12 * o1];
        end
    else
        if all(m == 12)
            P(i, :) = [y, o1];
        elseif all(m == 6 | m == 12)
            P(i, :) = [(y - 1960) * 2 + ceil(m / 6) - 1, 2 * o1];
        elseif all(mod(m, 3) == 0)
            P(i, :) = [(y - 1960) * 4 + ceil(m / 3) - 1, 4 * o1];
        else
            P(i, :) = [(y - 1960) * 12 + m - 1, 12 * o1];
        end
    end
end

function [P, daily] = perv_(s, mask, F, o)
    s = s(:);
    P = nan(numel(s), 2);
    dmy = dmy_(s);
    nz = find(~cellfun('isempty', s));
    if ~isempty(nz)
        [u, ~, j] = unique(s(nz));
        Pu = nan(numel(u), 2);
        if isempty(o.cache)
            % GNU Octave: no cache (containers.Map is slow to fill there)
            for i = 1:numel(u)
                Pu(i, :) = per_(u{i}, dmy, mask);
            end
        else
            pre = sprintf('%d%s%s', dmy, char(30), mask);
            for i = 1:numel(u)
                key = [pre, char(30), u{i}];
                if isKey(o.cache, key)
                    Pu(i, :) = o.cache(key);
                else
                    Pu(i, :) = per_(u{i}, dmy, mask);
                    o.cache(key) = Pu(i, :);
                end
            end
        end
        P(nz, :) = Pu(j(:), :);
    end
    % fiscal years: every YYYY/YY cell is followed by the next year
    if isempty(mask)
        fy = match_(trim_(s), ['^(?:1[6-9]|2[0-2])\d\d[', ws_(), ...
            ']?[/-][', ws_(), ']?\d\d$']);
        if sum(fy) >= 2
            k = true;
            for i = find(fy)'
                t = trim_(s{i});
                k = k && (mod(str2double(t(1:4)) + 1, 100) == ...
                    str2double(t(end - 1:end)));
            end
            if k
                for i = find(fy)'
                    t = trim_(s{i});
                    P(i, :) = [str2double(t(1:4)), 1];
                end
            end
        end
    end
    if nargout > 1, daily = P(:, 2) == 365; end
    P = days_(P, F, mask);
end

function n = ndist_(P)
    i = ~isnan(P(:, 2));
    if any(i)
        n = size(unique(P(i, :), 'rows'), 1);
    else
        n = 0;
    end
end

% periods from a row of years and the row of sub-labels below it
function P = hdr2_(a, b, mask)
    P = nan(numel(a), 2);
    y = NaN;
    for c = 1:numel(a)
        if ~isempty(a{c})
            pa = per_(a{c}, 0, mask);
        else
            pa = [NaN, NaN];
        end
        if pa(2) == 1
            y = pa(1);
        elseif ~isempty(a{c})
            y = NaN;
        end
        sb = sub_(b{c});
        if ~isnan(sb(1)) && ~isnan(y)
            P(c, :) = [mk_(y, sb(1), sb(2)), sb(1)];
        elseif pa(2) == 1 && isempty(b{c})
            P(c, :) = pa;
        end
    end
end

% ------------------------------------------------------------------------
% values
% ------------------------------------------------------------------------
% commas are decimal separators in the whole table if no cell has a
% decimal point and some cell can only be read so (1,5; 0,123; 1.234,5),
% or in a file delimited by semicolons or pipes, where 15,278 is 15.278
function dc = dcscan_(G, o)
    dc = false;
    if o.dpcomma || isempty(G), return; end
    s = regexprep(trim_(G(:)), ['[', ws_(), '''%]'], '');
    s = s(match_(s, '^[(+-]?\d*[.,]\d'));
    if isempty(s), return; end
    dot = any(match_(s, ['^[(+-]?(?:\d*\.(?:\d{1,2}|\d{4,})|0\.\d+|' ...
        '\d{1,3}(?:,\d{3})+\.\d+)\)?$']));
    dcm = any(match_(s, ['^[(+-]?(?:\d*,(?:\d{1,2}|\d{4,})|0,\d+|' ...
        '\d{1,3}(?:\.\d{3})+,\d+)\)?$']));
    if ~dcm && any(strcmp(o.dlm, {';', '|'}))
        dcm = any(match_(s, '^[(+-]?\d{1,3}(?:,\d{3})+\)?$'));
    end
    dc = dcm && ~dot;
end

function [x, miss] = num_(s0, o)
    W = ws_();
    s = trim_(s0(:));
    % flags after the value (12.3 p, : c) and footnote marks (12.3*)
    s = regexprep(s, ['^([^', W, ']+)[', W, ']+[A-Za-z]{1,3}$'], '$1');
    s = regexprep(s, '\*+$', '');
    codes = {'.', 'n/a', 'na', 'n.a.', 'nan', 'null', 'none', '-', '--', ...
        '---', uch_(8211), uch_(8212), '..', '...', 'x', ':', '#n/a', ...
        '#value!', '#div/0!', '#ref!', '#num!', 'nd'};
    codes = [codes, o.missing];
    miss = ismember(lower(s), codes);
    s(miss) = {''};
    s = strrep(s, uch_(8722), '-');
    ign = o.ignore;
    if ~isempty(ign)
        ch = regexp(ign, '.', 'match');
        for i = 1:numel(ch)
            s = strrep(s, ch{i}, '');
        end
    end
    s = regexprep(s, ['[', W, ''']'], '');
    s = regexprep(s, '^\((.+)\)$', '-$1');
    s = regexprep(s, '%$', '');
    if o.dpcomma
        s = strrep(s, '.', '');
        s = strrep(s, ',', '.');
    elseif o.dc
        % decimal commas found in the table (1,5; 1.234,5)
        m = match_(s, '^[+-]?\d{1,3}(?:\.\d{3})+(?:,\d*)?$');
        s(m) = strrep(s(m), '.', '');
        s = strrep(s, ',', '.');
    else
        m = match_(s, '^[+-]?\d{1,3}(?:,\d{3})+(?:\.\d*)?$');
        s(m) = strrep(s(m), ',', '');
    end
    x = strtoreal_(s);
    if o.percent
        x = x / 100;
    end
end

% ------------------------------------------------------------------------
% names, columns and groups
% ------------------------------------------------------------------------
function n = name_(s, fb)
    if xu_text_('octave')
        % Octave: PCRE with Unicode properties on UTF-8 text
        n = regexprep(lower(s), '[^\p{L}\p{N}_]', '');
        n = regexprep(n, '^[\p{N}_]+(?=\p{L})', '');
        dig = ~isempty(regexp(n, '^\p{N}', 'once'));
    else
        % MATLAB: no Unicode properties in regexp; isstrprop instead
        n = lower(s);
        L = isstrprop(n, 'alpha');
        N = isstrprop(n, 'digit');
        k = L | N | n == '_';
        n = n(k); L = L(k); N = N(k);
        f = find(L, 1);
        if ~isempty(f) && f > 1
            n = n(f:end); N = N(f:end);
        end
        dig = ~isempty(N) && N(1);
    end
    n = usub_(n, 32);
    res = {'_all', '_b', 'byte', '_coef', '_cons', 'double', 'float', 'if', ...
        'in', 'int', 'long', '_n', '_N', '_pi', '_pred', '_rc', '_skip', ...
        'strl', 'using', 'with'};
    if isempty(n) || dig || any(strcmp(res, n)) || ...
            ~isempty(regexp(n, '^str\d+$', 'once'))
        n = fb;
    end
end

function n = dedup_(n, taken)
    u = taken;
    for i = 1:numel(n)
        b = n{i};
        k = 1;
        while any(strcmp(u, n{i}))
            k = k + 1;
            ks = sprintf('%d', k);
            n{i} = [usub_(b, 32 - numel(ks) - 1), '_', ks];
        end
        u{end + 1} = n{i}; %#ok<AGROW>
    end
end

% positions (in the list of candidate columns) named in an option
function r = cols_(spec, nm, hd, lt, cn, opt)
    t = lower(spec);
    r = zeros(1, 0);
    for i = 1:numel(t)
        k = 0;
        for j = 1:numel(nm)
            if strcmp(t{i}, lower(nm{j})) || strcmp(t{i}, lower(lt{j})) || ...
                    strcmp(t{i}, name_(hd{j}, '')) || ...
                    strcmp(t{i}, sprintf('v%d', cn(j))) || ...
                    (~isempty(regexp(lt{j}, '^v\d+$', 'once')) && ...
                    strcmp(t{i}, letter_(cn(j))))
                k = j;
                break
            end
        end
        if ~k
            % panelimport: also the header text, such as "Country Name"
            tn = name_(t{i}, '');
            for j = 1:numel(nm)
                if strcmpi(trim_(t{i}), hd{j}) || ...
                        (~isempty(tn) && strcmp(tn, name_(hd{j}, '')))
                    k = j;
                    break
                end
            end
        end
        if ~k
            err_(111, sprintf('%s: column %s not found', opt, t{i}));
        end
        r = [r, k]; %#ok<AGROW>
    end
end

% Excel letters of the columns of a text file: 1 a, 27 aa
function l = letter_(c)
    l = '';
    n = c;
    while n > 0
        l = [char(97 + mod(n - 1, 26)), l]; %#ok<AGROW>
        n = floor((n - 1) / 26);
    end
end

function k = key_(S)
    k = repmat({''}, size(S, 1), 1);
    for j = 1:size(S, 2)
        k = strcat(k, {char(31)}, S(:, j));
    end
end

function [g, ng] = group_(k)
    if isempty(k)
        g = zeros(0, 1); ng = 0;
        return
    end
    [u, ~, g] = unique(k(:));
    g = g(:);
    ng = numel(u);
end

% the shortest prefix of the columns that, with x, identifies the rows
function k = prefix_(S, x)
    for k = 1:size(S, 2)
        [~, ng] = group_(key_([S(:, 1:k), x(:)]));
        if ng == size(S, 1)
            return
        end
    end
    k = size(S, 2);
end

% regex() keeps the rows where a cell matches; encode() relabels them
function keep = regex_(S, o)
    keep = false(size(S, 1), 1);
    for j = 1:size(S, 2)
        keep = keep | match_(S(:, j), o.regex);
    end
end

function s = encode_(s, o)
    alt = parts_(o.regex, false);
    enc = parts_(o.encode, true);
    for i = 1:min(numel(alt), numel(enc))
        m = match_(s, alt{i});
        s(m) = enc(i);
    end
end

function p = parts_(s, trimit)
    p = regexp(s, '\|', 'split');
    p = p(~cellfun('isempty', p));
    if trimit
        p = regexprep(p, '^ +| +$', '');
    end
end

% Eurostat TSV: a first column "a,b,c\time" joins the identifiers
function [G, vn, cc] = esplit_(G, vn, cc, o)
    bs = '\\';
    re = ['^[^', bs, ',]+(?:,[^', bs, ',]+)+', bs, '[^', bs, ']*$'];
    [Rn, C] = size(G);
    for c = 1:min(C, 3)
        h = 0;
        for r = 1:min(Rn, 100)
            if ~isempty(regexp(G{r, c}, re, 'once'))
                h = r;
                break
            end
        end
        if ~h, continue; end
        k = ncomma_(G{h, c});
        n = 0; ok = 0;
        for r = h + 1:Rn
            if isempty(G{r, c}), continue; end
            n = n + 1;
            ok = ok + (ncomma_(G{r, c}) == k);
        end
        if ~n || ok < 0.9 * n, continue; end
        H = repmat({''}, Rn, k + 1);
        for r = 1:Rn
            if r == h
                p = strfind(G{r, c}, '\');
                if isempty(p), p = 0; end
                H(r, :) = split_(G{r, c}(1:p(1) - 1), k);
            elseif r > h && ncomma_(G{r, c}) == k
                H(r, :) = split_(G{r, c}, k);
            else
                H{r, 1} = G{r, c};
            end
        end
        v1 = [vn(c), cellfun(@(i) sprintf('%s_%d', vn{c}, i), ...
            num2cell(2:k + 1), 'UniformOutput', false)];
        G  = [G(:, 1:c - 1), H, G(:, c + 1:end)];
        vn = [vn(1:c - 1), v1, vn(c + 1:end)];
        cc = [cc(1:c - 1), repmat(cc(c), 1, k + 1), cc(c + 1:end)];
        note_(o, sprintf(['note: the identifiers joined in column %d are ' ...
            'split at the commas'], c));
        return
    end
end

function n = ncomma_(s)
    n = sum(s == ',');
end

function p = split_(s, k)
    p = repmat({''}, 1, k + 1);
    for j = 1:k
        i = find(s == ',', 1);
        if isempty(i)
            p{j} = '';
        else
            p{j} = strtrim_(s(1:i - 1));
            s = s(i + 1:end);
        end
    end
    p{k + 1} = strtrim_(s);
end

function s = strtrim_(s)
    s = regexprep(s, '^ +| +$', '');
end

% columns with more than one distinct value
function v = varies_(S)
    v = false(1, size(S, 2));
    for j = 1:size(S, 2)
        v(j) = numel(unique(S(:, j))) > 1;
    end
end

% periods of a higher frequency (months, quarters, half years) converted
% to the lower frequency F of tfrequency() in a long table
function P = down_(P, F)
    for i = 1:size(P, 1)
        f = P(i, 2);
        if isnan(f) || f <= F || f > 12, continue; end
        if mod(f, F), continue; end
        y = floor(P(i, 1) / f) + 1960;
        k = mod(P(i, 1), f);
        if F == 1
            P(i, :) = [y, 1];
        else
            P(i, :) = [(y - 1960) * F + floor(k * F / f), F];
        end
    end
end

% whole numbers, constant within each group (missing values aside)
function r = fixed_(x, g)
    r = false;
    if ~any(~isnan(x)), return; end
    f = nan(max(g), 1);
    for i = 1:numel(x)
        if isnan(x(i)), continue; end
        if x(i) ~= floor(x(i)), return; end
        if isnan(f(g(i)))
            f(g(i)) = x(i);
        elseif f(g(i)) ~= x(i)
            return
        end
    end
    r = true;
end

% aggregate(): repeated rows of a unit and period combined
function A = agg_(X, u, ng, a)
    A  = nan(ng, size(X, 2));
    Nn = zeros(ng, size(X, 2));
    for i = 1:size(X, 1)
        g = u(i);
        for j = 1:size(X, 2)
            x = X(i, j);
            if isnan(x), continue; end
            switch a
                case 'first'
                    if ~Nn(g, j), A(g, j) = x; end
                case 'last'
                    A(g, j) = x;
                case 'min'
                    if Nn(g, j), A(g, j) = min(A(g, j), x); else, A(g, j) = x; end
                case 'max'
                    if Nn(g, j), A(g, j) = max(A(g, j), x); else, A(g, j) = x; end
                otherwise
                    if Nn(g, j), A(g, j) = A(g, j) + x; else, A(g, j) = x; end
            end
            Nn(g, j) = Nn(g, j) + 1;
        end
    end
    if strcmp(a, 'mean')
        A = A ./ Nn;
        A(Nn == 0) = NaN;
    end
end

% the frequency: tfrequency() or the most frequent one (ties: higher)
function F = mode_(f)
    Fh = [1, 2, 4, 12, 52, 365];
    cnt = 0;
    F = NaN;
    for i = 1:6
        k = sum(f == Fh(i));
        if k && k >= cnt
            cnt = k;
            F = Fh(i);
        end
    end
end

% ------------------------------------------------------------------------
% small helpers
% ------------------------------------------------------------------------
function err_(rc, msg)
    error(sprintf('panelimport:r%d', rc), '%s', msg);
end

function note_(o, msg)
    % notes are collected; panelimport prints them unless quiet
    o.notes(o.notes.Count + 1) = msg;
end

function s = g_(x)
    s = sprintf('%.15g', x);
end

function m = match_(s, p)
    m = ~cellfun('isempty', regexp(s, p, 'once'));
end

function W = ws_()
    W = xu_text_('ws');
end

function s = trim_(s)
    s = xu_text_('trim', s);
end

function s = usub_(s, n)
    s = xu_text_('sub', s, n);
end

function c = uch_(cp)
    c = xu_text_('char', cp);
end

function x = strtoreal_(s)
    x = xu_text_('real', s);
end

function [y, m, d] = ymd_(t)
    [y, m, d] = xu_time_('ymd', t);
end

function t = mdy_(m, d, y)
    t = xu_time_('mdy', m, d, y);
end

function s = tfmt_(t, F)
    s = xu_time_('fmt', t, F);
end

function s = tlab_(t, F)
    s = xu_time_('label', t, F);
end
