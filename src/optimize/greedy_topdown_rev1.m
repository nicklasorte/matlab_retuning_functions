function S = greedy_topdown_rev1(app, P, opts)
%greedy_topdown_rev1  Top-down first fit: each mover takes its highest candidate that clears.
%
%   S = greedy_topdown_rev1(app, P, Name=Value) takes a problem from
%   build_ga_problem_rev1 or build_staged_problem_rev1 and assigns
%   frequencies one node at a time, in the node order of ga_order_rev1
%   (weight and node_weight as there). Each moving node tries its
%   candidates from the highest down and takes the first one that clears
%   every row to a node that already has a frequency: fixed radars, ghosts
%   (other movers' current frequencies, where the problem keeps them), and
%   movers placed earlier. If no candidate clears, its whole radar
%   (radar_group) stays on its current frequencies, and a record of that
%   radar placed earlier goes back to its current frequency. Earlier nodes
%   were already checked against that frequency through the radar's ghost,
%   so going back adds no conflict. No search and no randomness.
%
%   Name-value options: weight ("links"), node_weight (custom weights,
%   one per node).
%
%   S fields: status ("solved" when no row conflicts; a row whose two
%   ends both sit on today's frequency is pre-existing and not counted),
%   plan_mhz and
%   plan_index (per GA column; plan_index 0 for a kept column), n_conflicts
%   (rows in conflict in the final plan, a check), kept_cols, weight,
%   n_nodes, seconds.
%
%   Built-ins considered: ga_order_rev1 for the order and candidate lists;
%   accumarray for the rows of each node; the first-fit loop is custom
%   (each choice depends on the ones before it).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    opts.weight (1, 1) string = "links"
    opts.node_weight (:, 1) double = zeros(0, 1)
end
t0 = tic;
O = ga_order_rev1([], P, weight=opts.weight, node_weight=opts.node_weight);
n_col = numel(P.moving_nodes);
n_rad = numel(P.radar_ids);
na = P.edges.node_a(:);
nb = P.edges.node_b(:);
req = P.edges.required_mhz(:);
ne = numel(req);
rows_of = accumarray([na; nb], [(1:ne)'; (1:ne)'], [P.n_nodes 1], @(x) {x});
F = P.fixed_freq_mhz(:);
has_f = ~isnan(F);
col_of_node = zeros(P.n_nodes, 1);
col_of_node(P.moving_nodes) = 1:n_col;
cur = P.fixed_freq_mhz(n_rad + (1:n_col)');       % ghosts follow the radars, in GA column order
if isfield(P, "radar_group")
    grp = P.radar_group(P.moving_nodes);
else
    grp = (1:n_col)';
end
kept = false(n_col, 1);
pick = zeros(n_col, 1);
for k = 1:O.n    % first fit in node order; built-ins considered: none (sequential choices)
    v = O.order(k);
    if has_f(v)
        continue                                   % fixed, ghost, or a record of a kept radar
    end
    r = rows_of{v};
    other = na(r);
    other(other == v) = nb(r(other == v));
    on = has_f(other);
    fo = F(other(on));
    rq = req(r(on));
    cand = O.cand{O.pos(v)};
    hit = 0;
    for q = 1:numel(cand)
        if all(abs(cand(q) - fo) >= rq)
            hit = q;
            break
        end
    end
    c = col_of_node(v);
    if hit > 0
        F(v) = cand(hit);
        has_f(v) = true;
        pick(c) = hit;
    else
        cols = find(grp == grp(c));                % the whole radar stays
        kept(cols) = true;
        F(P.moving_nodes(cols)) = cur(cols);
        has_f(P.moving_nodes(cols)) = true;
        pick(cols) = 0;
    end
end
% Movers the node order doesn't list (no rows) take their highest candidate.
for c = find(isnan(F(P.moving_nodes)))'    % a few nodes; built-ins considered: max per cell (cellfun) below
    v = P.moving_nodes(c);
    F(v) = max(P.candidates_mhz{c});
    pick(c) = find(sort(P.candidates_mhz{c}, "descend") == F(v), 1);
end
if any(isnan(F))
    error("retune:greedy", "%d nodes have no frequency after the first fit.", nnz(isnan(F)));
end
% A row whose two ends both sit on today's frequency (a kept radar next to
% another radar's ghost) is a pre-existing condition, not a plan conflict.
today = P.fixed_freq_mhz(:);
today(P.moving_nodes) = cur;
at_today = F == today;
bad = abs(F(na) - F(nb)) < req & ~(at_today(na) & at_today(nb));
plan = F(P.moving_nodes);
S = struct(status=string(ternary(any(bad), "conflicts", "solved")), plan_mhz=plan(:)', plan_index=pick(:)', ...
    n_conflicts=nnz(bad), kept_cols=find(kept), weight=O.weight_kind, n_nodes=P.n_nodes, seconds=toc(t0));
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
