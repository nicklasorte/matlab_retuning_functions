function T = unblock_report_rev1(app, radars, edges, stuck_groups, opts)
%unblock_report_rev1  What would free each stuck radar: shortfall, moving a blocker, another band.
%
%   T = unblock_report_rev1(app, radars, edges, stuck_groups) looks at each
%   stuck radar (a radar_group that can't be placed, for example from
%   exempt_infeasible_movers_rev1 or solve_exact_rev1) and tests the levers
%   that could free it (Nick, December 14, 2026). For each test, every
%   other stuck radar stays at its current frequency and every other mover
%   keeps moving, so a lever "frees" a radar only if the whole phase then
%   has a plan.
%
%   Levers, one row each:
%     shortfall      how many MHz short the radar's best channel is against
%                    everything that doesn't move (fixed radars and other
%                    movers' current frequencies), and which radar binds
%                    there. For a two-frequency radar the pair offset
%                    between its records counts too. frees is true when
%                    the shortfall is 0 (the radar fits on its own; its
%                    conflict is with other movers).
%     blocker_moves  one row per blocker (a fixed radar that rules out
%                    some of the stuck radar's channels; the n_blockers
%                    that rule out the most) that has candidates in
%                    blocker_candidates_mhz: that blocker moves in an
%                    earlier step, and the phase is searched again
%                    (solve_exact_rev1). In the same step it couldn't
%                    help: under any-order switching its old frequency
%                    still counts until it switches. So its old frequency
%                    is dropped, and its new channel must clear everyone's
%                    current and new frequencies.
%     band           one row per band in bands_mhz: the stuck radar's
%                    records take that band's candidates instead, and the
%                    phase is searched again.
%
%   radars        table: radar_id, moving, current_freq_mhz,
%                 candidates_mhz (cell), radar_group. Stuck radars appear
%                 as movers with their own candidates.
%   edges         table: tx, rx, required_mhz (directed)
%   stuck_groups  radar_group values of the stuck radars
%
%   T: radar_group, radar_ids (records joined by ", "), lever, detail
%   (blocker radar_id, or band "lo-hi"), status (solve_exact_rev1 status;
%   "" for shortfall), frees, shortfall_mhz (NaN except shortfall rows),
%   binding_radar_id.
%
%   Name-value options: blocker_candidates_mhz (cell, one per radar row;
%   empty means the radar can't move; default none), bands_mhz (cell of
%   candidate vectors; default none), n_blockers (3), max_nodes (1e7) and
%   max_seconds (120) per search.
%
%   Each search asks only whether a plan exists, so it skips the search
%   for the smallest conflicting set (solve_exact_rev1, find_core=false).
%
%   Built-ins: min and max with implicit expansion, accumarray (largest
%   separation per pair), sort, strjoin.
%   The searches use solve_exact_rev1; the problems build_ga_problem_rev1.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    radars table
    edges table
    stuck_groups (:, 1)
    opts.blocker_candidates_mhz cell = {}
    opts.bands_mhz cell = {}
    opts.n_blockers (1, 1) double {mustBeNonnegative} = 3
    opts.max_nodes (1, 1) double {mustBePositive} = 1e7
    opts.max_seconds (1, 1) double {mustBePositive} = 120
end

ids = string(radars.radar_id);
grp = radars.radar_group;
alt = opts.blocker_candidates_mhz;
if isempty(alt)
    alt = cell(height(radars), 1);
end
if numel(alt) ~= height(radars)
    error("retune:unblockReport", "blocker_candidates_mhz needs one cell per radar row (%d), got %d.", height(radars), numel(alt));
end
in_stuck = ismember(grp, stuck_groups);
base = radars;
base.moving(in_stuck) = false;
base.candidates_mhz(in_stuck) = num2cell(base.current_freq_mhz(in_stuck));
% Largest required separation per pair of radar rows, either direction
% (0 where no edge), so ranking the blockers needs no search of the edge
% table.
[~, e_tx] = ismember(string(edges.tx), ids);
[~, e_rx] = ismember(string(edges.rx), ids);
known = e_tx > 0 & e_rx > 0;
n_rad = height(radars);
req_pair = accumarray([e_tx(known), e_rx(known); e_rx(known), e_tx(known)], ...
    [edges.required_mhz(known); edges.required_mhz(known)], [n_rad, n_rad], @max, 0, true);

parts = cell(numel(stuck_groups), 1);
for gi = 1:numel(stuck_groups)    % one stuck radar at a time; built-ins considered: each test is its own search
    g = stuck_groups(gi);
    m = grp == g;
    R = base;
    R.moving(m) = true;
    R.candidates_mhz(m) = radars.candidates_mhz(m);
    name = strjoin(ids(m), ", ");
    out = table();

    % Shortfall.
    P = build_ga_problem_rev1([], R, edges);
    [sf, bind] = shortfall(P, m);
    out = [out; one_row(g, name, "shortfall", "", "", sf == 0, sf, bind)]; %#ok<AGROW> a few rows per radar

    % Blockers: fixed radars with an edge to the stuck records, ranked by
    % how many of the records' candidates they rule out.
    rec = find(m);
    fixed_rows = find(~R.moving);
    blocked = zeros(numel(fixed_rows), 1);
    f_fixed = R.current_freq_mhz(fixed_rows)';
    for r = rec'    % one or two records; built-ins considered: implicit expansion counts every blocker at once
        req = full(req_pair(r, fixed_rows));
        blocked = blocked + sum(abs(radars.candidates_mhz{r}(:) - f_fixed) < req, 1)';
    end
    [blocked, ord] = sort(blocked, "descend");
    fixed_rows = fixed_rows(ord);
    keep = blocked > 0;
    fixed_rows = fixed_rows(keep);
    fixed_rows = fixed_rows(1:min(opts.n_blockers, numel(fixed_rows)));
    for f = fixed_rows'
        if isempty(alt{f})
            continue
        end
        R2 = R;
        R2.moving(f) = true;
        R2.candidates_mhz{f} = alt{f}(:);
        P2 = build_ga_problem_rev1([], R2, edges);
        % The blocker moves in an earlier step: its old frequency is gone
        % before this phase, so drop its ghost's edges. Its new channel
        % still clears everyone's current and new frequencies.
        gh = find(P2.node_kind == "ghost" & P2.radar_of_node == f);
        P2.edges = P2.edges(~ismember(P2.edges.node_a, gh) & ~ismember(P2.edges.node_b, gh), :);
        S = solve_exact_rev1([], P2, max_nodes=opts.max_nodes, max_seconds=opts.max_seconds, find_core=false);
        out = [out; one_row(g, name, "blocker_moves", ids(f), S.status, S.status == "solved", NaN, "")]; %#ok<AGROW>
    end

    % Other bands.
    for b = 1:numel(opts.bands_mhz)
        band = opts.bands_mhz{b}(:);
        R2 = R;
        R2.candidates_mhz(m) = {band};
        S = solve_exact_rev1([], build_ga_problem_rev1([], R2, edges), max_nodes=opts.max_nodes, max_seconds=opts.max_seconds, find_core=false);
        out = [out; one_row(g, name, "band", compose("%g-%g", min(band), max(band)), S.status, S.status == "solved", NaN, "")]; %#ok<AGROW>
    end
    parts{gi} = out;
end
T = vertcat(parts{:});
end

function t = one_row(g, name, lever, detail, status, frees, sf, bind)
t = table(g, string(name), string(lever), string(detail), string(status), logical(frees), sf, string(bind), ...
    VariableNames=["radar_group", "radar_ids", "lever", "detail", "status", "frees", "shortfall_mhz", "binding_radar_id"]);
end

function [sf, bind] = shortfall(P, m)
% Best worst margin of the stuck records against nodes with one fixed
% frequency; for two records, their pair offset counts too.
mv = P.moving_nodes(:);
col_of = zeros(P.n_nodes, 1);
col_of(mv) = 1:numel(mv);
E = P.edges;
ids = string(P.radar_ids);
cols = find(m(P.radar_of_node(mv)));
marg = cell(numel(cols), 1);
who = cell(numel(cols), 1);
for i = 1:numel(cols)    % one or two records; built-ins considered: min with implicit expansion does the work
    k = cols(i);
    node = mv(k);
    c = P.candidates_mhz{k}(:);
    sa = E.node_a == node & col_of(E.node_b) == 0;
    sb = E.node_b == node & col_of(E.node_a) == 0;
    other = [E.node_b(sa); E.node_a(sb)];
    req = [E.required_mhz(sa); E.required_mhz(sb)];
    if isempty(other)
        marg{i} = Inf(size(c));
        who{i} = strings(size(c));
        continue
    end
    M = abs(c - P.fixed_freq_mhz(other)') - req';
    [marg{i}, j] = min(M, [], 2);
    who{i} = ids(P.radar_of_node(other(j)));
end
if numel(cols) == 2
    x = P.candidates_mhz{cols(1)}(:);
    y = P.candidates_mhz{cols(2)}(:);
    e = (E.node_a == mv(cols(1)) & E.node_b == mv(cols(2))) | (E.node_a == mv(cols(2)) & E.node_b == mv(cols(1)));
    off = max([E.required_mhz(e); 0]);
    gap = abs(x - y') - off;
    A = repmat(marg{1}, 1, numel(y));
    B = repmat(marg{2}', numel(x), 1);
    W = min(min(A, B), gap);
    [best, idx] = max(W(:));
    [ix, iy] = ind2sub(size(W), idx);
    % A record's own blocker binds before the pair offset when they tie
    % (red team RT-06): no choice of the other record helps it.
    if A(ix, iy) == best
        bind = who{1}(ix);
    elseif B(ix, iy) == best
        bind = who{2}(iy);
    else
        bind = ids(P.radar_of_node(mv(cols(2)))) + " (pair offset)";
    end
else
    best = Inf;
    bind = "";
    for i = 1:numel(cols)
        [b, j] = max(marg{i});
        if b < best
            best = b;
            bind = who{i}(j);
        end
    end
end
sf = max(0, -best);
if isinf(best)
    bind = "";
end
end
