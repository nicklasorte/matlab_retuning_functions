function [ok, why] = cpsat_nesting_rev1(Rx, Ex, Ry, Ey)
%cpsat_nesting_rev1  Whether every plan of CP-SAT problem X is a plan of problem Y.
%
%   [ok, why] = cpsat_nesting_rev1(Rx, Ex, Ry, Ey) compares two problems
%   for cpsat_assign_rev1 (records R, rows E with columns a, b,
%   required_mhz, or tx, rx, required_mhz). X is nested in Y (ok true)
%   when:
%     - both have the same records (record_id), and every column but
%       cand_lo_mhz, cand_hi_mhz and hint_freq_mhz is equal record by
%       record (steps, groups, current frequencies, weights, goal levels,
%       must_move), so both have the same goals;
%     - each record's candidate range in X sits inside its range in Y;
%     - every directed row of Y is in X with a required separation at
%       least as large (X may have more rows).
%   Then X's feasible plans are a subset of Y's, so for a maximized goal
%   (with every goal above held at the same values) X's best can't exceed
%   Y's: Y's proven bounds bound X. The caller must also check that both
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
for v = cx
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
