function ids = needed_case_ids_rev1(app, mode, all_ids, lb_cases, margin_case)
%needed_case_ids_rev1  The link budget cases a run computes.
%
%   ids = needed_case_ids_rev1(app, mode, all_ids, lb_cases, margin_case)
%   returns, in sheet order, the case_ids stage 2g runs (Nick, December
%   17, 2026, 23:07: run the cases only when asked):
%     mode "all"     every case of the link_budget_cases sheet
%     mode "needed"  the cases the scenarios name (lb_case; blank is the
%                    baseline) and the margin case ("" when the margin is
%                    off)
%     mode "none"    no case; errors when a scenario or the margin names
%                    one
%   all_ids: the sheet's case_ids. Errors (retune:linkBudgetCases) on a
%   named case the sheet doesn't have.
%
%   Built-ins: ismember, strtrim (a set filter in sheet order).
arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    mode (1, 1) string {mustBeMember(mode, ["all", "needed", "none"])}
    all_ids (:, 1) string
    lb_cases (:, 1) string
    margin_case (1, 1) string
end
named = strtrim([lb_cases; margin_case]);
named = unique(named(named ~= "" & ~ismissing(named)));
bad = named(~ismember(named, all_ids));
if ~isempty(bad)
    error("retune:linkBudgetCases", "Cases named by a scenario or the margin aren't in the link_budget_cases sheet: %s", ...
        strjoin(bad, ", "));
end
switch mode
    case "all"
        ids = all_ids;
    case "needed"
        ids = all_ids(ismember(all_ids, named));
    otherwise
        if ~isempty(named)
            error("retune:linkBudgetCases", "run_cases is none, but these cases are named by a scenario or the margin: %s", ...
                strjoin(named, ", "));
        end
        ids = strings(0, 1);
end
end
