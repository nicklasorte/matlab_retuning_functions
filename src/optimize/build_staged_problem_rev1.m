function P = build_staged_problem_rev1(app, radars, edges, step)
%build_staged_problem_rev1  One problem for two steps solved together.
%
%   P = build_staged_problem_rev1(app, radars, edges, step) builds the
%   problem of build_ga_problem_rev1 for radars that move in two steps
%   (Nick, December 14, 2026). Step 1 finishes before step 2 starts:
%     - Within a step, radars switch in any order, as before.
%     - A step-1 radar's old frequency is gone before step 2, so its
%       ghost no longer constrains step-2 radars.
%     - A step-1 radar's new channel must still clear the current
%       frequency of every step-2 radar (they haven't moved yet) and
%       every new frequency (all stay on the air after step 2).
%   Solving the two steps together can find plans that two separate
%   steps miss, because step 1 then picks channels that leave room for
%   step 2. Solve with solve_exact_rev1.
%
%   step  one value per radar row: 0 for a fixed radar, 1 or 2 for a mover
%
%   P is the build_ga_problem_rev1 struct with the step-1 ghosts' edges to
%   step-2 radars removed, plus P.step (per radar row).
%
%   Errors: retune:stagedProblem (wrong length, a mover without step 1 or
%   2, a fixed radar with a step).
%
%   Built-ins: ismember. The problem comes from build_ga_problem_rev1.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    radars table
    edges table
    step (:, 1) double
end

if numel(step) ~= height(radars)
    error("retune:stagedProblem", "step needs one value per radar row (%d), got %d.", height(radars), numel(step));
end
mov = logical(radars.moving);
if any(mov & ~ismember(step, [1 2])) || any(~mov & step ~= 0)
    error("retune:stagedProblem", "Movers need step 1 or 2 and fixed radars step 0.");
end
P = build_ga_problem_rev1([], radars, edges);
n = height(radars);
node_step = zeros(P.n_nodes, 1);
node_step(1:n) = step;
ghost = P.node_kind == "ghost";
ghost_step = zeros(P.n_nodes, 1);
ghost_step(ghost) = step(P.radar_of_node(ghost));
a = P.edges.node_a;
b = P.edges.node_b;
drop = (ghost_step(a) == 1 & node_step(b) == 2) | (ghost_step(b) == 1 & node_step(a) == 2);
P.edges = P.edges(~drop, :);
P.inc_a = P.inc_a(~drop, :);                     % keep the GA incidence in step with the edges
P.inc_b = P.inc_b(~drop, :);
P.step = step;
end
