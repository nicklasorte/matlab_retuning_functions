function [ok, why] = cpsat_nesting_rev1(Rx, Ex, Ry, Ey)
%cpsat_nesting_rev1  Whether every plan of CP-SAT problem X is a plan of problem Y.
%
%   [ok, why] = cpsat_nesting_rev1(Rx, Ex, Ry, Ey) compares two problems
%   for cpsat_assign_rev1 (records R, rows E with columns a, b,
%   required_mhz, or tx, rx, required_mhz). X is nested in Y (ok true)
%   when:
%     - both have the same records (record_id), and every column but
%       cand_lo_mhz, cand_hi_mhz, hint_freq_mhz and the goal level
%       penalties is equal record by record (steps, groups, current
%       frequencies, first and second goal weights, must_move);
%     - every goal level penalty of X is at least Y's on every plan: the
%       level columns L<k>_below_mhz, L<k>_short_mhz, L<k>_over_mhz with
%       their weights L<k>_w_below, L<k>_w_short, L<k>_w_over (lists
%       separated by ";") match term by term, where X's weight is at least
%       Y's, X's below and short thresholds at least Y's, X's over
%       threshold at most Y's, and X may add terms. Terms with weight 0
%       count for nothing. A negative weight (a reward) must match exactly.
%       Then for any plan X's level value is at most Y's;
%     - each record's candidate range in X sits inside its range in Y;
%     - every directed row of Y is in X with a required separation at
%       least as large (X may have more rows).
%   Then X's feasible plans are a subset of Y's and score no better, so for
%   a maximized goal (with every goal above held at Y's values, which a
%   plan of X can then only meet if it meets them in Y too) X's best can't
%   exceed Y's: Y's proven bounds bound X. The caller must also check that both
%   ran in the same mode with no soft rows. why names the first
%   difference ("" when nested).
%
%   Built-ins: ismember, isequaln (column by column), join considered (a
%   key match with ismember is simpler for directed rows).
arguments
    Rx table
    Ex table
    Ry table
    Ey table
end
ok = false;
idx = @(R) string(R.record_id);
[sx, ix] = sort(idx(Rx));
[sy, iy] = sort(idx(Ry));
if numel(sx) ~= numel(sy) || any(sx ~= sy)
    why = "records differ";
    return
end
Rx = Rx(ix, :); Ry = Ry(iy, :);
vx = string(Rx.Properties.VariableNames); vy = string(Ry.Properties.VariableNames);
free = ["cand_lo_mhz", "cand_hi_mhz", "hint_freq_mhz"];
cx = setdiff(vx, free); cy = setdiff(vy, free);
if ~isequal(sort(cx), sort(cy))
    why = "record columns differ: " + strjoin(setxor(cx, cy), ", ");
    return
end
pen = matches(cx, regexpPattern("L\d+_(below|short|over)_mhz|L\d+_w_(below|short|over)"));
for v = cx(~pen)
    a = Rx.(v); b = Ry.(v);
    if isstring(a) || iscellstr(a) || isstring(b) || iscellstr(b)
        a = string(a); b = string(b);
        a(ismissing(a)) = ""; b(ismissing(b)) = "";
        same = isequal(a, b);
    else
        same = isequaln(double(a), double(b));
    end
    if ~same
        why = "column " + v + " differs";
        return
    end
end
for v = cx(pen & contains(cx, "_mhz"))
    kind = string(regexp(v, "(below|short|over)", "match", "once"));
    w = replace(v, kind + "_mhz", "w_" + kind);
    if ~ismember(w, cx)
        why = "column " + v + " has no weight column " + w;
        return
    end
    for q = 1:height(Rx)
        [okq, msg] = penalty_dominates(cell_text(Rx.(v), q), cell_text(Rx.(w), q), ...
            cell_text(Ry.(v), q), cell_text(Ry.(w), q), kind);
        if ~okq
            why = v + " of " + sx(q) + ": " + msg;
            return
        end
    end
end
lo_x = double(Rx.cand_lo_mhz); hi_x = double(Rx.cand_hi_mhz);
lo_y = double(Ry.cand_lo_mhz); hi_y = double(Ry.cand_hi_mhz);
has_x = isfinite(lo_x) & isfinite(hi_x);
has_y = isfinite(lo_y) & isfinite(hi_y);
bad = has_x & (~has_y | lo_x < lo_y | hi_x > hi_y);
if any(bad)
    why = "candidate range of " + sx(find(bad, 1)) + " isn't inside the looser problem's range";
    return
end
key = @(E) pair_key(E);
[kx, rx] = key(Ex); [ky, ry] = key(Ey);
[in, at] = ismember(ky, kx);
if ~all(in)
    why = "row " + ky(find(~in, 1)) + " of the looser problem is missing";
    return
end
small = rx(at) < ry - 1e-9;
if any(small)
    why = "row " + ky(find(small, 1)) + " is smaller than in the looser problem";
    return
end
ok = true;
why = "";
end

function [k, r] = pair_key(E)
% Directed row keys "a>b" and their separations (columns a, b or tx, rx).
v = string(E.Properties.VariableNames);
if all(ismember(["a", "b"], v))
    a = string(E.a); b = string(E.b);
else
    a = string(E.tx); b = string(E.rx);
end
k = a + ">" + b;
r = double(E.required_mhz);
end

function t = cell_text(col, q)
% One cell as text ("" for missing or NaN).
if isnumeric(col) || islogical(col)
    v = double(col(q));
    if isnan(v), t = ""; else, t = compose("%.15g", v); end
else
    t = string(col(q));
    if ismissing(t) || lower(strtrim(t)) == "nan", t = ""; end
end
end

function v = list_of(t)
% A ";" list of numbers ([] for "").
t = strtrim(t);
if t == ""
    v = zeros(1, 0);
    return
end
v = str2double(split(t, ";"))';
if any(isnan(v))
    error("retune:cpsat", "Goal level value isn't a list of numbers: %s", t);
end
end

function [ok, msg] = penalty_dominates(tx, wx, ty, wy, kind)
% X's penalty terms at least Y's on every plan (term by term; X may add
% terms; weight-0 terms dropped; negative weights must match exactly).
ok = false; msg = "";
[ax, bx] = deal(list_of(tx), list_of(wx));
[ay, by] = deal(list_of(ty), list_of(wy));
if numel(ax) ~= numel(bx) || numel(ay) ~= numel(by)
    msg = "thresholds and weights differ in length";
    return
end
if any(bx < 0) || any(by < 0)
    ok = isequal(ax, ay) && isequal(bx, by);
    if ~ok, msg = "a negative weight (a reward) differs"; end
    return
end
keep_x = bx ~= 0; keep_y = by ~= 0;
ax = ax(keep_x); bx = bx(keep_x); ay = ay(keep_y); by = by(keep_y);
if numel(ax) < numel(ay)
    msg = "has fewer penalty terms than the looser problem";
    return
end
n = numel(ay);
if any(bx(1:n) < by)
    msg = "a weight is smaller than in the looser problem";
    return
end
if kind == "over"
    worse = ax(1:n) > ay;
else
    worse = ax(1:n) < ay;
end
if any(worse)
    msg = "a threshold gives less penalty than in the looser problem";
    return
end
ok = true;
end
