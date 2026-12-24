function margin_cases = check_scenarios_rev1(app, scen, base, case_ids, purpose, has_limits)
%check_scenarios_rev1  Stop before any step runs when a scenario can't be solved.
%
%   margin_cases = check_scenarios_rev1(app, scen, base, case_ids, purpose,
%   has_limits) checks every row of the scenarios sheet the way stage 2s
%   (retune_scenarios_rev1) will, which runs only after path loss.
%     scen        scenarios sheet (text)
%     base        CP-SAT settings sheet (setting, value; text)
%     case_ids    case_id column of link_budget_cases (may be empty)
%     purpose     "criterion" or "screen", one per case
%     has_limits  true when the run has a channel_limits sheet
%   margin_cases  link budget cases the scenarios' margins need: a
%                 scenario's own margin_case, or the baseline's
%
%   Errors: retune:inputsWorkbook; retune:scenarios (order_by_looser_rev1).
%
%   Built-ins: ismember, setdiff, unique.
arguments
    app
    scen table
    base table
    case_ids (:, 1) string
    purpose (:, 1) string
    has_limits (1, 1) logical
end
v = string(scen.Properties.VariableNames);
if ~ismember("scenario", v)
    error("retune:inputsWorkbook", "The scenarios sheet needs a scenario column.");
end
name = strtrim(fillmissing(scen.scenario, "constant", ""));
if any(~matches(name, regexpPattern("[-A-Za-z0-9_]+"))) || numel(unique(name)) ~= numel(name)
    error("retune:inputsWorkbook", "Scenario names must be unique, not blank, and use letters, digits, ""_"" and ""-"".");
end
own = ["scenario", "group", "label", "source", "lb_case", "ceiling_mhz", "add_mhz", "looser"];
bad = setdiff(v, [own'; strtrim(base.setting); cpsat_optional_settings_rev1(app)]);
if ~isempty(bad)
    error("retune:inputsWorkbook", "Scenario columns that are neither scenario fields nor CP-SAT settings: %s", strjoin(bad, ", "));
end
col = @(f) column(scen, f);
order_by_looser_rev1(app, table(name, col("looser"), VariableNames=["scenario", "looser"]));
lb = col("lb_case");
lost = lb ~= "" & ~ismember(lb, case_ids(purpose ~= "screen"));
if any(lost)
    error("retune:inputsWorkbook", "Scenario %s: lb_case %s isn't a criterion case of link_budget_cases.", name(find(lost, 1)), lb(find(lost, 1)));
end
if any(str2double(col("ceiling_mhz")) <= 0)
    error("retune:inputsWorkbook", "Scenario %s: ceiling_mhz must be above 0.", name(find(str2double(col("ceiling_mhz")) <= 0, 1)));
end
margin_cases = strings(0, 1);
for k = 1:height(scen)       % one settings read per scenario
    c = scenario_settings_rev1(app, base, scen(k, :), "scenario " + name(k));
    if c.margin_mhz > 0
        if ~ismember(c.margin_case, case_ids)
            error("retune:inputsWorkbook", "Scenario %s: margin_case %s isn't in the link_budget_cases sheet.", name(k), c.margin_case);
        end
        margin_cases(end + 1, 1) = c.margin_case; %#ok<AGROW> a few
    end
    if c.first_goal == "on"
        error("retune:inputsWorkbook", "Scenario %s has first_goal on, which needs a groups file the pipeline doesn't have; run it with retune_scenarios_rev1 on the finished rev folder.", name(k));
    end
    if c.channel_limits == "on" && ~has_limits
        error("retune:inputsWorkbook", "Scenario %s has channel_limits on, but the run has no channel_limits sheet.", name(k));
    end
end
margin_cases = unique(margin_cases);
end

function x = column(T, f)
x = strings(height(T), 1);
if ismember(f, string(T.Properties.VariableNames))
    x = strtrim(fillmissing(string(T.(f)), "constant", ""));
end
end
