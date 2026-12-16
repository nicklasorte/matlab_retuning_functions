function [lead, row] = ga_first_conflict_rev1(app, F, fa, sb, req, act, opts)
%ga_first_conflict_rev1  First conflict of each plan, walking the rows in check order and stopping there.
%
%   [lead, row] = ga_first_conflict_rev1(app, F, fa, sb, req, act) checks
%   the rows in check order (sorted by their earlier node's position) and
%   stops for a plan at its first conflicting row, as Nick's GA does
%   (while_fitness_check_group_rev2 walks the node groups and stops at the
%   first group with interference). Rows after that aren't checked: their
%   radars may still change.
%
%   F     plans-by-n frequencies (MHz), one column per node position
%   fa    rows' earlier node positions (sorted ascending), sb the later
%   req   rows' required separations (MHz); act  logical, rows to check
%
%   lead  per plan: nodes before the first conflicting group (fa - 1),
%         n when no checked row conflicts
%   row   per plan: index of the first conflicting row, 0 when none
%
%   The walk goes in blocks of rows (option block, default 256): each
%   block is checked for the plans still open, vectorized, and plans with
%   a conflict in it leave the walk. The result doesn't depend on the
%   block size.
%
%   Built-ins: abs, any, max (first true per row).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    F (:, :) double
    fa (:, 1) double
    sb (:, 1) double
    req (:, 1) double
    act (:, 1) logical
    opts.block (1, 1) double {mustBeInteger, mustBePositive} = 256
end

[np, n] = size(F);
lead = repmat(n, np, 1);
row = zeros(np, 1);
rows = find(act);
open_ = (1:np)';
for s = 1:opts.block:numel(rows)
    if isempty(open_)
        break
    end
    r = rows(s:min(s + opts.block - 1, numel(rows)));
    conf = abs(F(open_, fa(r)) - F(open_, sb(r))) < req(r)';
    [has, j] = max(conf, [], 2);
    hit = open_(has);
    row(hit) = r(j(has));
    lead(hit) = fa(row(hit)) - 1;
    open_ = open_(~has);
end
end
