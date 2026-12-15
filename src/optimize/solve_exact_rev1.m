function S = solve_exact_rev1(app, P, opts)
%solve_exact_rev1  Exact search on a GA problem: a plan, or proof that none exists.
%
%   S = solve_exact_rev1(app, P) takes a problem from build_ga_problem_rev1
%   and searches every combination of candidates, so it either finds a plan
%   that clears every GA edge or proves that no plan exists. Use it to tell
%   a problem with no solution from a GA that is stuck.
%
%   Method:
%     1. Each mover's candidates are pruned against every node with one
%        fixed frequency: fixed radars and the ghosts of other movers'
%        current frequencies (any-order switching).
%     2. Movers joined by edges form connected groups (conncomp); each
%        group is searched on its own.
%     3. Depth-first search with forward checking: assign the mover with
%        the fewest candidates left, remove its neighbors' candidates
%        within the required separation, and back up when a neighbor has
%        none left. The search keeps its own stack (no recursion), holds
%        each mover's open candidates as a logical column on one grid of
%        all candidate values, and tests "none left" from each neighbor's
%        lowest and highest open candidate before it touches a column.
%     4. For a group with no plan, a deletion filter finds the smallest
%        conflicting set: each mover is dropped in turn and stays out if
%        the rest still has no plan. Every mover left in the set is needed
%        for the conflict.
%
%   S fields:
%     status          "solved", "infeasible" (proven for at least one
%                     group), or "limit" (the search stopped at max_nodes
%                     or max_seconds before proving either)
%     plan_mhz        new frequency per GA column (NaN where its group has
%                     no plan)
%     domain_size     candidates per GA column after step 1
%     components      table: component, n_cols, status, n_search_nodes,
%                     radar_ids (the group's radar_id values joined by ", ")
%     core_radar_ids  radar_id of every mover in a smallest conflicting
%                     set (string column; empty when solved)
%     core_exact      false if a limit cut the deletion filter short, so
%                     the set may not be the smallest
%
%   Name-value options:
%     max_nodes         assignments per search (1e7)
%     max_seconds       seconds for the whole call (600)
%     filter_max_nodes  assignments per search of the deletion filter
%                       (step 4); the default, Inf, means max_nodes. A
%                       filter search that stops at this limit leaves its
%                       mover in the set and sets core_exact to false, as
%                       a search that stops at max_nodes does. A smaller
%                       value bounds the time step 4 spends on a mover the
%                       search can neither drop nor prove needed.
%     find_core         true (default) runs step 4. false skips it and
%                       stops at the first group with no plan: status is
%                       "infeasible", core_radar_ids is empty, core_exact
%                       is false, and later groups have status
%                       "not_searched". Use it when only the status
%                       matters (unblock_report_rev1).
%
%   A filter search on a set that holds a mover with no candidate left
%   after step 1 has no plan, so it's decided without a search (the search
%   would return at once with the same answer).
%
%   Built-ins: graph and conncomp (groups), abs with implicit expansion,
%   accumarray and mat2cell (neighbor lists), unique and ismember (the
%   candidate grid), max per column (first and last open candidate).
%   No built-in solves a constraint search without the Optimization
%   Toolbox (intlinprog isn't available).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    opts.max_nodes (1, 1) double {mustBePositive} = 1e7
    opts.max_seconds (1, 1) double {mustBePositive} = 600
    opts.filter_max_nodes (1, 1) double {mustBePositive} = Inf
    opts.find_core (1, 1) logical = true
end

mv = P.moving_nodes(:);
n = numel(mv);
col_of = zeros(P.n_nodes, 1);
col_of(mv) = 1:n;
ids = P.radar_ids(P.radar_of_node(mv));
ids = string(ids(:));
E = P.edges;
ka = col_of(E.node_a);
kb = col_of(E.node_b);

% 1. Prune against fixed-frequency nodes.
cand = cell(n, 1);
for k = 1:n    % one candidate list per mover; built-ins considered: lists differ in length
    c = P.candidates_mhz{k}(:);
    keep = true(size(c));
    sa = find(ka == k & kb == 0);
    sb = find(kb == k & ka == 0);
    other = [E.node_b(sa); E.node_a(sb)];
    req = [E.required_mhz(sa); E.required_mhz(sb)];
    if ~isempty(other)
        keep = all(abs(c - P.fixed_freq_mhz(other)') >= req', 2);
    end
    cand{k} = c(keep);
end
domain_size = cellfun(@numel, cand);

% Mover-to-mover edges as neighbor lists.
both = ka > 0 & kb > 0;
pa = ka(both);
pb = kb(both);
pr = E.required_mhz(both);
% Two rows for one pair of movers count once, at the larger separation.
[pair, ~, gi] = unique(reshape([min(pa, pb), max(pa, pb)], [], 2), "rows");
pair = reshape(pair, [], 2);         % a problem with no mover-to-mover edge has no rows
pa = pair(:, 1);
pb = pair(:, 2);
pr = accumarray(gi(:), pr(:), [size(pair, 1), 1], @max);
% One grid of every candidate value, lowest first: a mover's open
% candidates are a logical column on it.
fgrid = unique(vertcat(cand{:}, zeros(0, 1)));
ng = numel(fgrid);
gap = min([diff(fgrid); Inf]);        % smallest step between two candidate values
K = struct(nc=domain_size, grid=fgrid, open=false(ng, n));
K.gi = cell(n, 1);                   % grid row of each candidate, in list order
for k = 1:n    % one list per mover; built-ins considered: lists differ in length
    [~, K.gi{k}] = ismember(cand{k}, fgrid);
    if numel(unique(K.gi{k})) ~= domain_size(k)
        error("retune:exactSearch", "Mover %s lists a candidate frequency more than once.", ids(k));
    end
    K.open(K.gi{k}, k) = true;
end
% Neighbor lists. A separation of 0 MHz rules nothing out. One no larger
% than the grid's smallest step rules out only the neighbor's candidate
% equal to the assigned frequency (a "point" neighbor); a larger one rules
% out a span of candidates (a "span" neighbor).
live = pr > 0;
from = [pa(live); pb(live)];
to = [pb(live); pa(live)];
sep = [pr(live); pr(live)];
is_point = sep <= gap;
[K.nb_point, ~] = neighbor_lists(from(is_point), to(is_point), sep(is_point), n);
[K.nb_span, K.nr_span] = neighbor_lists(from(~is_point), to(~is_point), sep(~is_point), n);

% 2. Groups.
G = graph(pa, pb, [], n);
comp = conncomp(G)';
nc = max([comp; 0]);
plan = NaN(n, 1);
st = strings(nc, 1);
nodes_used = zeros(nc, 1);
core = strings(0, 1);
core_exact = true;
t0 = tic;
lim = struct(max_nodes=opts.max_nodes, max_seconds=opts.max_seconds, t0=t0);
flim = lim;                                   % limits of the deletion filter's searches
flim.max_nodes = min(opts.max_nodes, opts.filter_max_nodes);
no_cand = domain_size == 0;                   % movers with no candidate left after step 1
st(:) = "not_searched";
for g = 1:nc
    cols = find(comp == g);
    [res, vals, nn] = search(cols, K, lim);
    nodes_used(g) = nn;
    st(g) = res;
    if res == "solved"
        plan(cols) = vals;
    elseif res == "infeasible"
        if ~opts.find_core
            core_exact = false;
            break
        end
        % 4. Deletion filter.
        keep_cols = cols;
        n_no_cand = nnz(no_cand(cols));       % movers with no candidate still in keep_cols
        for c = cols'
            trial = keep_cols(keep_cols ~= c);    % keep_cols is sorted and unique: same set as setdiff
            if isempty(trial)
                continue
            end
            if n_no_cand - no_cand(c) > 0
                r2 = "infeasible";            % trial holds a mover with no candidate: no search needed
            else
                r2 = search(trial, K, flim);
            end
            if r2 == "infeasible"
                n_no_cand = n_no_cand - no_cand(c);
                keep_cols = trial;
            elseif r2 == "limit"
                core_exact = false;
            end
        end
        core = [core; ids(keep_cols)]; %#ok<AGROW> one block per infeasible group
    end
end

if any(st == "infeasible")
    status = "infeasible";
elseif any(st == "limit")
    status = "limit";
else
    status = "solved";
end
names = strings(nc, 1);
n_cols = zeros(nc, 1);
for g = 1:nc
    names(g) = strjoin(ids(comp == g), ", ");
    n_cols(g) = nnz(comp == g);
end
S = struct(status=status, plan_mhz=plan, domain_size=domain_size, ...
    components=table((1:nc)', n_cols, st, nodes_used, names, ...
    VariableNames=["component", "n_cols", "status", "n_search_nodes", "radar_ids"]), ...
    core_radar_ids=core, core_exact=core_exact);
end

function [nb, nr] = neighbor_lists(from, to, sep, n)
% Cell per mover: its neighbors (column indexes) and their separations.
[from, order] = sort(from);
per = accumarray(from, 1, [n, 1]);
nb = mat2cell(to(order), per, 1);
nr = mat2cell(sep(order), per, 1);
end

function [res, vals, nodes] = search(cols, K, lim)
% Depth-first search over the movers in cols, without recursion. It visits
% the same assignments in the same order as the recursive search it
% replaces (fewest candidates first, lowest column on ties, candidates in
% list order), so the result and the node count are the same.
%   K.grid     every candidate value, lowest first
%   K.open     grid-by-mover logical: the candidates left after step 1
%   K.gi       grid row of each mover's candidates, in list order
%   K.nc       candidates per mover
%   K.nb_point neighbors whose separation rules out only an equal candidate
%   K.nb_span, K.nr_span  neighbors whose separation rules out a span
n = numel(K.nc);
vals = [];
nodes = 0;
if any(K.nc(cols) == 0)
    res = "infeasible";
    return
end
fgrid = K.grid;
ng = numel(fgrid);
D = K.open;                         % open candidates, one column per mover
active = false(n, 1);               % in cols and not picked yet
active(cols) = true;
cnt = Inf(n, 1);                    % open candidates; Inf when not active
cnt(cols) = K.nc(cols);
[lo, hi] = open_ends(D, fgrid);      % lowest and highest open candidate
assigned = NaN(n, 1);
n_free = numel(cols);
depth = 0;
var_at = zeros(n_free, 1);          % mover picked at each depth
try_list = cell(n_free, 1);         % grid rows of its open candidates when it was picked,
try_dead = cell(n_free, 1);         % which of them leave a neighbor with none,
try_pos = zeros(n_free, 1);         % and the one being tried
up_at = cell(n_free, 1);            % its point and span neighbors still to assign
us_at = cell(n_free, 1);
rs_at = cell(n_free, 1);
sv_p = cell(n_free, 1);             % undo data of the assignment at each depth: point neighbors changed,
sv_pe = cell(n_free, 1);            % those whose lowest or highest changed, with the old values,
sv_plo = cell(n_free, 1);
sv_phi = cell(n_free, 1);
sv_D = cell(n_free, 1);             % and the span neighbors' columns, counts, and ends
sv_cnt = cell(n_free, 1);
sv_lo = cell(n_free, 1);
sv_hi = cell(n_free, 1);
pick_next = true;
while true
    if pick_next
        if n_free == 0
            res = "solved";
            vals = assigned(cols);
            return
        end
        [~, v] = min(cnt);          % fewest open candidates; lowest column on ties
        depth = depth + 1;
        var_at(depth) = v;
        g = K.gi{v};
        g = reshape(g(D(g, v)), 1, []);     % open candidates in list order
        xs = reshape(fgrid(g), 1, []);
        up = K.nb_point{v};
        up = reshape(up(active(up)), [], 1);
        us = K.nb_span{v};
        m = active(us);
        us = reshape(us(m), [], 1);
        r = reshape(K.nr_span{v}(m), [], 1);
        % A neighbor has no candidate left when every open one is ruled
        % out: for a point neighbor, when its one open candidate equals x;
        % for a span neighbor, when its lowest and its highest both lie
        % within r of x. One test per candidate of v, for all at once.
        try_dead{depth} = any(cnt(up) == 1 & lo(up) == xs, 1) | any(abs(lo(us) - xs) < r & abs(hi(us) - xs) < r, 1);
        try_list{depth} = g;
        try_pos(depth) = 0;
        up_at{depth} = up;
        us_at{depth} = us;
        rs_at{depth} = r';
        active(v) = false;          % out of the neighbor updates while it's being tried
        cnt(v) = Inf;
        n_free = n_free - 1;
        pick_next = false;
    end
    % Next candidate of the mover at this depth. Candidates that leave a
    % neighbor with none each count as one assignment, as before.
    g = try_list{depth};
    dead = try_dead{depth};
    p = try_pos(depth) + 1;
    p0 = p;
    nx = numel(g);
    while p <= nx && dead(p)
        p = p + 1;
    end
    tried = p - p0 + (p <= nx);     % assignments counted in this pass
    if nodes + tried > lim.max_nodes || toc(lim.t0) > lim.max_seconds
        nodes = min(nodes + tried, lim.max_nodes + 1);
        res = "limit";
        return
    end
    nodes = nodes + tried;
    v = var_at(depth);
    if p > nx
        % Every candidate of v failed: back up one level.
        active(v) = true;
        cnt(v) = nx;
        n_free = n_free + 1;
        depth = depth - 1;
        if depth == 0
            res = "infeasible";
            return
        end
        % Undo the assignment at that level; its next candidate is tried.
        gx = try_list{depth}(try_pos(depth));
        u = sv_p{depth};
        D(gx + (u - 1) * ng) = true;
        cnt(u) = cnt(u) + 1;
        u = sv_pe{depth};
        lo(u) = sv_plo{depth};
        hi(u) = sv_phi{depth};
        u = us_at{depth};
        D(:, u) = sv_D{depth};
        cnt(u) = sv_cnt{depth};
        lo(u) = sv_lo{depth};
        hi(u) = sv_hi{depth};
        assigned(var_at(depth)) = NaN;
        continue
    end
    try_pos(depth) = p;
    gx = g(p);
    x = fgrid(gx);
    % Point neighbors: close the candidate equal to x where it's open.
    u = up_at{depth};
    at = gx + (u - 1) * ng;
    was = D(at);
    u = u(was);
    D(at(was)) = false;
    cnt(u) = cnt(u) - 1;
    sv_p{depth} = u;
    ends = u(lo(u) == x | hi(u) == x);      % their lowest or highest was x
    sv_pe{depth} = ends;
    sv_plo{depth} = lo(ends);
    sv_phi{depth} = hi(ends);
    if ~isempty(ends)
        [lo(ends), hi(ends)] = open_ends(D(:, ends), fgrid);
    end
    % Span neighbors: close every open candidate within r of x.
    u = us_at{depth};
    Du = D(:, u);
    sv_D{depth} = Du;
    sv_cnt{depth} = cnt(u);
    sv_lo{depth} = lo(u);
    sv_hi{depth} = hi(u);
    if ~isempty(u)
        r = rs_at{depth};
        Du = Du & abs(fgrid - x) >= r;
        D(:, u) = Du;
        cnt(u) = sum(Du, 1)';
        ends = abs(lo(u) - x) < r' | abs(hi(u) - x) < r';   % lowest or highest just closed
        if any(ends)
            [lo(u(ends)), hi(u(ends))] = open_ends(Du(:, ends), fgrid);
        end
    end
    assigned(v) = x;
    pick_next = true;
end
end

function [lo, hi] = open_ends(D, fgrid)
% Lowest and highest open candidate per column of D (NaN for a column with
% none). grid rises, so they sit at the first and the last true row.
ng = numel(fgrid);
[any_open, first] = max(D, [], 1);
[~, last] = max(flipud(D), [], 1);
lo = reshape(fgrid(first), [], 1);
hi = reshape(fgrid(ng + 1 - last), [], 1);
lo(~any_open) = NaN;
hi(~any_open) = NaN;
end
