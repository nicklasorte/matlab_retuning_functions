function [radars, step, new_f, R] = reinsert_kept_rev1(app, radars, edges, step, new_f, cand0, kept)
%reinsert_kept_rev1  Give each kept radar one more try at a new channel once the plan is solved.
%
%   [radars, step, new_f, R] = reinsert_kept_rev1(app, radars, edges, step,
%   new_f, cand0, kept) takes a solved staged plan and, one kept radar at a
%   time (in kept order), looks for a channel that clears every required
%   separation with every other radar on its planned frequency. Movers
%   keep their planned channel but still count as movers, so the any-order
%   rule holds: the radar must clear every other mover's current and new
%   frequency (build_staged_problem_rev1; step 1 ghosts don't bind step 2).
%   A radar that fits moves back into its step and the next try sees it on
%   its new channel. A radar that doesn't fit stays where it is.
%
%   Keeping radars during the search can keep more than needed: on the
%   rev3 lower-48 run, 3 of the 6 radars kept for GA conflicts fit back in
%   (red team RT-01; Nick, December 15, 2026: add that pass).
%
%   radars  staged radar table at the end of the search: radar_id, moving,
%           current_freq_mhz, candidates_mhz, radar_group
%   edges   required separations (tx, rx, required_mhz); pass the required
%           ones only, so an optional separation can't block a radar
%   step    0, 1, or 2 per row (0 for kept and fixed radars)
%   new_f   planned frequency per row (current frequency where not moving)
%   cand0   candidates per row before any radar was kept (cell)
%   kept    table with radar_id and step (the step the radar would have
%           moved in)
%
%   R: radar_id, step, new_freq_mhz for each record moved back in.
%
%   Built-ins: ismember, unique. Each try is a one-radar exact search
%   (solve_exact_rev1), since only that radar has more than one candidate.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    radars table
    edges table
    step (:, 1) double
    new_f (:, 1) double
    cand0 (:, 1) cell
    kept table
end

ids = string(radars.radar_id);
R = table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_id", "step", "new_freq_mhz"]);
if height(kept) == 0
    return
end
[ok, kr] = ismember(string(kept.radar_id), ids);
if ~all(ok)
    error("retune:reinsertKept", "%d kept records aren't in the radar table.", sum(~ok));
end
groups = unique(radars.radar_group(kr), "stable");
for q = 1:numel(groups)    % one try per kept radar; built-ins considered: none searches channels under these rules
    rows = radars.radar_group == groups(q);
    st = kept.step(ismember(string(kept.radar_id), ids(rows)));
    if any(st ~= st(1)) || ~ismember(st(1), [1 2])
        error("retune:reinsertKept", "Kept radar %s has no single step 1 or 2.", ids(find(rows, 1)));
    end
    trial = radars;
    mov = step > 0;
    trial.moving = mov;
    trial.candidates_mhz(mov) = num2cell(new_f(mov));      % other movers on their planned channel
    trial.candidates_mhz(~mov) = num2cell(trial.current_freq_mhz(~mov));
    trial.moving(rows) = true;
    trial.candidates_mhz(rows) = cand0(rows);
    trial_step = step;
    trial_step(rows) = st(1);
    P = build_staged_problem_rev1([], trial, edges, trial_step);
    S = solve_exact_rev1([], P);
    if S.status ~= "solved"
        continue
    end
    f = new_f;
    f(P.radar_of_node(P.moving_nodes)) = S.plan_mhz;
    new_f(rows) = f(rows);
    step(rows) = st(1);
    radars.moving(rows) = true;
    radars.candidates_mhz(rows) = cand0(rows);
    R = [R; table(ids(rows), step(rows), new_f(rows), VariableNames=R.Properties.VariableNames)]; %#ok<AGROW> a few radars
end
end
