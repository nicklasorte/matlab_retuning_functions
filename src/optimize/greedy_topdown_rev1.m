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
%   one per node), switch_order ("any", the default, or "sequenced").
%
%   switch_order = "sequenced" (Nick, December 15, 2026: "Allow switching
%   order"): radars switch in the order they're placed, a whole radar at a
%   time (its records together), step-1 radars before step-2 radars when
%   the problem has P.step. A radar's new frequency must clear the current
%   frequency (ghost) of every radar that switches after it and every
%   frequency already placed; once a radar switches, its old frequency no
%   longer binds the radars after it. S.switch_order lists the GA columns
%   in switch order (kept radars don't switch).
%
%   S fields: status ("solved" when no row conflicts; a row whose two
%   ends both sit on today's frequency is pre-existing and not counted),
%   plan_mhz and
%   plan_index (per GA column; plan_index 0 for a kept column), n_conflicts
%   (rows in conflict in the final plan, a check), kept_cols, switch_order
%   (GA columns in switch order; for "any", the placing order), weight,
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
    opts.switch_order (1, 1) string {mustBeMember(opts.switch_order, ["any", "sequenced"])} = "any"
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
order_cols = zeros(0, 1);
if opts.switch_order == "sequenced"
    % Ghost node of each GA column (its current frequency).
    ghost_of_col = zeros(n_col, 1);
    gn = find(P.node_kind == "ghost");
    gc = col_of_node(P.radar_of_node(gn));
    ghost_of_col(gc(gc > 0)) = gn(gc > 0);
    % Visit order: node order of the movers, step 1 before step 2.
    vis = O.order(:);
    vis = vis(col_of_node(vis) > 0);
    if isfield(P, "step")
        st = P.step(P.radar_of_node(vis));
        [~, o] = sort(st, "ascend");                % sort is stable: node order within a step
        vis = vis(o);
    end
    done_grp = false(n_col, 1);
    for v = vis'    % one radar at a time; built-ins considered: none (each switch depends on the ones before)
        c = col_of_node(v);
        if done_grp(c)
            continue
        end
        cols = find(grp == grp(c));
        [~, oo] = sort(O.pos(P.moving_nodes(cols)));
        cols = cols(oo);
        done_grp(cols) = true;
        ok_all = true;
        for c2 = cols'    % the radar's records, in node order
            v2 = P.moving_nodes(c2);
            r = rows_of{v2};
            other = na(r);
            other(other == v2) = nb(r(other == v2));
            on = has_f(other);
            fo = F(other(on));
            rq = req(r(on));
            cand = O.cand{O.pos(v2)};
            hit = 0;
            for q = 1:numel(cand)
                if all(abs(cand(q) - fo) >= rq)
                    hit = q;
                    break
                end
            end
            if hit == 0
                ok_all = false;
                break
            end
            F(v2) = cand(hit);
            has_f(v2) = true;
            pick(c2) = hit;
        end
        if ok_all
            order_cols = [order_cols; cols]; %#ok<AGROW> one radar per pass
            g_nodes = ghost_of_col(cols);
            g_nodes = g_nodes(g_nodes > 0);
            has_f(g_nodes) = false;                 % its old frequency is gone
        else
            kept(cols) = true;
            F(P.moving_nodes(cols)) = cur(cols);
            has_f(P.moving_nodes(cols)) = true;
            pick(cols) = 0;
        end
    end
end
for k = 1:O.n * (opts.switch_order == "any")    % first fit in node order; built-ins considered: none (sequential choices)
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
        order_cols(end + 1, 1) = c; %#ok<AGROW> placing order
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
    order_cols(end + 1, 1) = c; %#ok<AGROW> a few nodes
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
if opts.switch_order == "sequenced"
    % A ghost binds only the radars that switched before its radar; the
    % switch-by-switch check above already enforced that, so rows to the
    % ghosts of switched radars aren't final-plan conflicts.
    is_g = P.node_kind == "ghost";
    sw_g = false(P.n_nodes, 1);
    gsw = ghost_of_col(order_cols);
    sw_g(gsw(gsw > 0)) = true;
    bad = bad & ~(is_g(na) & sw_g(na)) & ~(is_g(nb) & sw_g(nb));
end
plan = F(P.moving_nodes);
S = struct(status=string(ternary(any(bad), "conflicts", "solved")), plan_mhz=plan(:)', plan_index=pick(:)', ...
    n_conflicts=nnz(bad), kept_cols=find(kept), switch_order=order_cols, weight=O.weight_kind, n_nodes=P.n_nodes, seconds=toc(t0));
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
