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
%        none left.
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
%   Built-ins: graph and conncomp (groups), abs with implicit expansion.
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
nbr = cell(n, 1);
for k = 1:n    % adjacency per mover; built-ins considered: graph doesn't carry a per-edge value lookup this simply
    s1 = pa == k;
    s2 = pb == k;
    nbr{k} = [[pb(s1); pa(s2)], [pr(s1); pr(s2)]];
end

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
    [res, vals, nn] = search(cols, cand, nbr, lim);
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
                r2 = search(trial, cand, nbr, flim);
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

function [res, vals, nodes] = search(cols, cand, nbr, lim)
% Depth-first search over the movers in cols (indexes into cand).
in_set = false(numel(cand), 1);
in_set(cols) = true;
dom = cell(numel(cand), 1);
for c = cols'
    dom{c} = true(numel(cand{c}), 1);
    if ~any(dom{c})
        res = "infeasible";
        vals = [];
        nodes = 0;
        return
    end
end
assigned = NaN(numel(cand), 1);
nodes = 0;
[ok, assigned, nodes, hit] = dfs(assigned, dom, nodes);
if hit
    res = "limit";
    vals = [];
elseif ok
    res = "solved";
    vals = assigned(cols);
else
    res = "infeasible";
    vals = [];
end

    function [ok, a, nodes, hit] = dfs(a, d, nodes)
        hit = false;
        free = cols(isnan(a(cols)));
        if isempty(free)
            ok = true;
            return
        end
        cnt = cellfun(@nnz, d(free));
        [~, i] = min(cnt);
        v = free(i);
        vals_v = cand{v}(d{v});
        for x = vals_v'
            nodes = nodes + 1;
            if nodes > lim.max_nodes || toc(lim.t0) > lim.max_seconds
                ok = false;
                hit = true;
                return
            end
            d2 = d;
            dead = false;
            nb = nbr{v};
            for q = 1:size(nb, 1)
                u = nb(q, 1);
                if ~in_set(u) || ~isnan(a(u))
                    continue
                end
                d2{u} = d2{u} & abs(cand{u} - x) >= nb(q, 2);
                if ~any(d2{u})
                    dead = true;
                    break
                end
            end
            if dead
                continue
            end
            a2 = a;
            a2(v) = x;
            [ok, a3, nodes, hit] = dfs(a2, d2, nodes);
            if ok
                a = a3;
                return
            end
            if hit
                return
            end
        end
        ok = false;
    end
end
