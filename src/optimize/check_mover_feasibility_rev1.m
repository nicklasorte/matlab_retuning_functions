function F = check_mover_feasibility_rev1(app, P)
%check_mover_feasibility_rev1  Candidates each mover has against everything that doesn't move.
%
%   F = check_mover_feasibility_rev1(app, P) takes a problem from
%   build_ga_problem_rev1 and, for each moving radar, counts the
%   candidates that clear every GA edge to a node with one fixed
%   frequency: fixed radars and the ghosts of other movers' current
%   frequencies. Edges between two movers are left out (they depend on
%   the plan). A mover with 0 feasible candidates can't be placed by any
%   plan, so the phase can't be solved with it moving. Run this before a
%   GA run.
%
%   F: one row per mover in GA column order: col, radar_id, n_candidates,
%   n_feasible, tightest_required_mhz (largest separation to a fixed
%   node), tightest_against (radar_id of that node's radar; for a ghost,
%   the moving radar it stands for), tightest_kind ("radar" or "ghost").
%
%   Built-ins: abs with implicit expansion, all, max.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
end

E = P.edges;
nn = P.n_nodes;
is_mov = false(nn, 1);
is_mov(P.moving_nodes) = true;
f = P.fixed_freq_mhz(:);
mv = P.moving_nodes(:);
n_mov = numel(mv);
n_cand = zeros(n_mov, 1);
n_feas = zeros(n_mov, 1);
tight = zeros(n_mov, 1);
tight_node = NaN(n_mov, 1);
for k = 1:n_mov    % one candidate list per mover; built-ins considered: a single matrix needs equal-length lists
    i = mv(k);
    c = P.candidates_mhz{k}(:);
    a_side = E.node_a == i & ~is_mov(E.node_b);
    b_side = E.node_b == i & ~is_mov(E.node_a);
    other = [E.node_b(a_side); E.node_a(b_side)];
    req = [E.required_mhz(a_side); E.required_mhz(b_side)];
    n_cand(k) = numel(c);
    if isempty(other)
        n_feas(k) = numel(c);
        continue
    end
    ok = all(abs(c - f(other)') >= req', 2);
    n_feas(k) = sum(ok);
    [tight(k), j] = max(req);
    tight_node(k) = other(j);
end
rid = P.radar_ids(:);
has = ~isnan(tight_node);
against = rid(ones(n_mov, 1));                  % same type as radar_id (numeric or text)
against(has) = rid(P.radar_of_node(tight_node(has)));
against(~has) = missing;
kind = strings(n_mov, 1);
kind(has) = P.node_kind(tight_node(has));
F = table((1:n_mov)', rid(P.radar_of_node(mv)), n_cand, n_feas, tight, against, kind, ...
    VariableNames=["col", "radar_id", "n_candidates", "n_feasible", "tightest_required_mhz", "tightest_against", "tightest_kind"]);
end
