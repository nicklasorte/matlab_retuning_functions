function p = group_prctile_rev1(g, x, ng, pct)
%GROUP_PRCTILE_REV1 Percentile of x within each group, vectorized, same values as prctile.
%   p = GROUP_PRCTILE_REV1(g, x, ng, pct) returns an ng-by-1 vector: p(k)
%   is prctile(x(g == k), pct) for every group k in 1..ng, and NaN for a
%   group with no member. g holds group numbers (positive integers up to
%   ng), x the values (no NaN), pct a percentile in [0, 100].
%
%   Method (prctile's, MATLAB R2025b): the n sorted values of a group sit at
%   percentiles 100*((1:n) - 0.5)/n; the pct-th percentile sits at position
%   n*pct/100 + 0.5, interpolated linearly between neighbors and clamped to
%   the smallest and largest value. One sort of [g x] and index arithmetic
%   replace a loop of prctile calls.
%   Built-ins considered: prctile (one call per group: a loop), splitapply
%   (skips empty groups and calls prctile per group), quantile with
%   grouping (none in base MATLAB). Built-ins used: sortrows, accumarray,
%   cumsum.
arguments
    g (:, 1) double {mustBeInteger, mustBePositive}
    x (:, 1) double {mustBeNonNaN}
    ng (1, 1) double {mustBeInteger, mustBePositive}
    pct (1, 1) double {mustBeInRange(pct, 0, 100)}
end
if numel(g) ~= numel(x)
    error("retune:groupPrctile", "g and x must have the same length (%d and %d).", numel(g), numel(x));
end
if any(g > ng)
    error("retune:groupPrctile", "a group number is above ng = %d.", ng);
end
s = sortrows([g x]);                                 % by group, then value
n = accumarray(s(:, 1), 1, [ng 1]);                  % members per group
first = cumsum([0; n(1:end-1)]);                     % offset of each group in s
p = NaN(ng, 1);
k = find(n > 0);
pos = min(max(n(k) * pct / 100 + 0.5, 1), n(k));    % clamped position within the group
lo = floor(pos);
hi = min(lo + 1, n(k));
v = s(:, 2);
p(k) = v(first(k) + lo) + (pos - lo) .* (v(first(k) + hi) - v(first(k) + lo));
end
