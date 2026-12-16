function [radars, exempt] = exempt_infeasible_movers_rev1(app, radars, edges, opts)
%exempt_infeasible_movers_rev1  Keep radars fixed when no candidate can work for them.
%
%   [radars, exempt] = exempt_infeasible_movers_rev1(app, radars, edges)
%   builds the problem (build_ga_problem_rev1), checks every mover against
%   everything that doesn't move (check_mover_feasibility_rev1), and makes
%   each mover with 0 feasible candidates fixed at its current frequency,
%   together with every other record of the same radar (radar_group, when
%   present). It repeats until every remaining mover has a feasible
%   candidate, since a newly fixed radar can block another mover.
%
%   Nick (December 14, 2026): in a phase that can't be fully solved, the
%   blocked radars stay where they are and the rest are solved.
%
%   exempt: one row per record made fixed: radar_id, radar_group (or the
%   row number without that column), current_freq_mhz, round (pass of the
%   loop), blocked_radar_id (the record that had no feasible candidate),
%   tightest_required_mhz, tightest_against.
%
%   Name-value options: max_rounds (default 50; more rounds raise
%   retune:gaExempt); step (one value per radar row: 0 fixed, 1 or 2 the
%   mover's step), to check against the staged problem
%   (build_staged_problem_rev1), where a step-1 mover's old frequency
%   doesn't block step-2 movers.
%
%   Built-ins: ismember, unique, vertcat.

arguments
    app
    radars table
    edges table
    opts.max_rounds (1, 1) double {mustBeInteger, mustBePositive} = 50
    opts.step (:, 1) double = zeros(0, 1)
end

if ismember("radar_group", radars.Properties.VariableNames)
    grp = findgroups(radars.radar_group);
else
    grp = (1:height(radars))';
end
parts = cell(0, 1);
if ~isempty(opts.step) && numel(opts.step) ~= height(radars)
    error("retune:gaExempt", "step needs one value per radar row (%d).", height(radars));
end
for round = 1:opts.max_rounds + 1
    if round > opts.max_rounds
        error("retune:gaExempt", "Movers were still blocked after %d rounds.", opts.max_rounds);
    end
    if ~any(radars.moving)
        break
    end
    if isempty(opts.step)
        F = check_mover_feasibility_rev1(app, build_ga_problem_rev1(app, radars, edges));
    else
        st = opts.step;
        st(~radars.moving) = 0;                     % fixed in an earlier round
        F = check_mover_feasibility_rev1(app, build_staged_problem_rev1(app, radars, edges, st));
    end
    blocked = F(F.n_feasible == 0, :);
    if isempty(blocked)
        break
    end
    [~, brow] = ismember(blocked.radar_id, radars.radar_id);
    for b = 1:height(blocked)   % one blocked mover at a time; built-ins considered: the reasons differ per row
        rows = find(grp == grp(brow(b)) & radars.moving);
        if isempty(rows)
            continue                                % already fixed by an earlier row this round
        end
        radars.moving(rows) = false;
        radars.candidates_mhz(rows) = num2cell(radars.current_freq_mhz(rows));
        g = grp(rows);
        parts{end + 1, 1} = table(radars.radar_id(rows), g, radars.current_freq_mhz(rows), ...
            repmat(round, numel(rows), 1), repmat(blocked.radar_id(b), numel(rows), 1), ...
            repmat(blocked.tightest_required_mhz(b), numel(rows), 1), repmat(blocked.tightest_against(b), numel(rows), 1), ...
            VariableNames=["radar_id", "radar_group", "current_freq_mhz", "round", "blocked_radar_id", ...
            "tightest_required_mhz", "tightest_against"]); %#ok<AGROW> a few rows per round
    end
end
if isempty(parts)
    exempt = table(radars.radar_id([]), zeros(0, 1), zeros(0, 1), zeros(0, 1), radars.radar_id([]), zeros(0, 1), ...
        radars.radar_id([]), VariableNames=["radar_id", "radar_group", "current_freq_mhz", "round", ...
        "blocked_radar_id", "tightest_required_mhz", "tightest_against"]);
else
    exempt = vertcat(parts{:});
end
end
