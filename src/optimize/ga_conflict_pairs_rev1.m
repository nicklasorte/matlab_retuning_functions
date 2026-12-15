function [C, keep_ids] = ga_conflict_pairs_rev1(app, P, plan_index)
%ga_conflict_pairs_rev1  Conflicting pairs of a GA plan and the moving radars to keep in place.
%
%   [C, keep_ids] = ga_conflict_pairs_rev1(app, P, plan_index) lists every
%   GA edge of P (build_ga_problem_rev1 or build_staged_problem_rev1) that
%   the plan breaks: |f_a - f_b| < required separation, the test
%   ga_fitness_rev1 counts. plan_index is one candidate index per GA column
%   (ga_solve_rev1's S.plan_index).
%
%   C columns: node_a, node_b, radar_a, radar_b, kind_a, kind_b ("radar"
%   or "ghost", a mover's current frequency), required_mhz, f_a_mhz,
%   f_b_mhz, separation_mhz.
%
%   keep_ids: radar_id of each mover at a conflicting end (unique, sorted,
%   string column). When the GA can't clear every conflict, these radars
%   stay on their current frequencies (Nick, December 15, 2026: keep the
%   radars of the conflicting pairs). A fixed radar or a ghost end isn't
%   listed: keeping it in place can't clear its conflict.
%
%   Built-ins: implicit expansion, ismember, unique.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    plan_index (1, :) double {mustBeInteger, mustBePositive}
end

n_mov = numel(P.moving_nodes);
if numel(plan_index) ~= n_mov
    error("retune:gaConflicts", "plan_index has %d values; the problem has %d moving radars.", numel(plan_index), n_mov);
end
f = P.fixed_freq_mhz(:);
for k = 1:n_mov    % one candidate list per radar; built-ins considered: cellfun builds the same vector less clearly
    c = P.candidates_mhz{k};
    if plan_index(k) > numel(c)
        error("retune:gaConflicts", "plan_index(%d) points past the radar's %d candidates.", k, numel(c));
    end
    f(P.moving_nodes(k)) = c(plan_index(k));
end
E = P.edges;
sep = abs(f(E.node_a) - f(E.node_b));
bad = sep < E.required_mhz;
a = E.node_a(bad);
b = E.node_b(bad);
ids = string(P.radar_ids(:));
kind = string(P.node_kind(:));
C = table(a, b, ids(P.radar_of_node(a)), ids(P.radar_of_node(b)), kind(a), kind(b), ...
    E.required_mhz(bad), f(a), f(b), sep(bad), VariableNames=["node_a", "node_b", "radar_a", "radar_b", ...
    "kind_a", "kind_b", "required_mhz", "f_a_mhz", "f_b_mhz", "separation_mhz"]);
ends = [a; b];
mv = ends(ismember(ends, P.moving_nodes));
keep_ids = unique(ids(P.radar_of_node(mv)));
keep_ids = keep_ids(:);
if isempty(keep_ids)
    keep_ids = strings(0, 1);
end
end
