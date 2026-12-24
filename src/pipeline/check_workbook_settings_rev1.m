function check_workbook_settings_rev1(app, ps, base, scen, cases, config_dir)
%check_workbook_settings_rev1  Stop early when the workbook settings can't give a workbook.
%
%   check_workbook_settings_rev1(app, ps, base, scen, cases, config_dir) checks the
%   workbook_* rows of the pipeline settings ps
%   (retune_pipeline_settings_rev1) against the plans they name, before
%   any step runs. Nothing to check when ps.workbook_plans is empty.
%     base   CP-SAT settings sheet (setting, value; text)
%     scen   scenarios sheet (text; may be empty)
%     cases  link_budget_cases sheet (text; may be empty)
%     config_dir  link budget configuration (pair_inputs, run_settings)
%
%   The workbook has one link budget sheet for every plan it shows, so:
%   - the run solves with CP-SAT on calculated separations, with gmf_cap
%     record or radar, and every step runs
%   - every named scenario is in the sheet, runs, and keeps the base
%     separation rule and link budget
%   - a plan with a margin takes it from a case at ps.workbook_screen_in_db
%     with the baseline's ITM reliability and gain percentile, and has the
%     size ps.workbook_margin_mhz
%   - the screen isn't above any pair's I/N criterion
%   - a radar that drops to one frequency releases the other first
%     (release_first), so a record is either in the plan or released
%   - Excel takes the sheet names, and each group rule is family/agency
%
%   The CP-SAT settings are read by read_cpsat_settings_rev1, as the solver
%   reads them. The pipeline checks the group names after step 1, when it
%   has the records (workbook_group_names_rev1).
%
%   Errors: retune:inputsWorkbook.
%
%   Built-ins: ismember, str2double.
arguments
    app
    ps (1, 1) struct
    base table
    scen table
    cases table
    config_dir (1, 1) string
end
if isempty(ps.workbook_plans), return, end
base = base(:, ["setting", "value"]);        % a real sheet also has unit and source columns
base.setting = strtrim(base.setting);
base.value = strtrim(fillmissing(base.value, "constant", ""));
if ps.step3_engine ~= "cpsat" || ps.stop_after_step == 2
    error("retune:inputsWorkbook", "workbook_plans needs every step to run and step3_engine = cpsat.");
end
b = read_settings(base, "final");
if b.separation ~= "calculated" || b.gmf_cap == "radar_kept"
    error("retune:inputsWorkbook", "workbook_plans needs separation = calculated and gmf_cap record or radar.");
end
msg = sheet_name_problem_rev1(app, ["Link budget"; ps.workbook_sheets(:)]);
if msg ~= ""
    error("retune:inputsWorkbook", "workbook_plans: %s", msg);
end
if any(count(ps.workbook_groups(:, 1), "/") ~= 1)
    error("retune:inputsWorkbook", "workbook_groups: each rule must be family/agency=group name.");
end
if strlength(ps.workbook_page_header) + count(ps.workbook_page_header, "&") > 250
    error("retune:inputsWorkbook", "workbook_page_header is longer than 250 characters (each & counts twice).");
end
pairs = as_text(fullfile(config_dir, "pair_inputs_rev1.csv"));
if ps.workbook_screen_in_db > min(str2double(pairs.in_db))
    error("retune:inputsWorkbook", "workbook_screen_in_db is %g dB, above the lowest I/N criterion in pair_inputs (%g dB): pairs with a separation would have no row.", ...
        ps.workbook_screen_in_db, min(str2double(pairs.in_db)));
end
for p = ps.workbook_plans(:)'
    c = b;
    if p ~= "final"
        k = zeros(0, 1);
        if ps.run_scenarios && ~isempty(scen), k = find(strtrim(scen.scenario) == p); end
        if ~isscalar(k)
            error("retune:inputsWorkbook", "workbook_plans names %s, which this run doesn't solve (setting run_scenarios, inputs sheet scenarios).", p);
        end
        r = scen(k, :);
        c = read_settings(overlay(base, r), p);
        for f = ["separation", "calculated_ceiling_mhz", "gmf_cap", "gmf_cap_from_mhz"]
            if ~isequaln(c.(f), b.(f))
                error("retune:inputsWorkbook", "workbook_plans: scenario %s has its own %s; the workbook shows the baseline's separations.", p, f);
            end
        end
        if cell_text(r, "lb_case") ~= "" || isfinite(str2double(cell_text(r, "ceiling_mhz"))) || str2double(cell_text(r, "add_mhz")) > 0
            error("retune:inputsWorkbook", "workbook_plans: scenario %s has its own link budget (lb_case, ceiling_mhz or add_mhz).", p);
        end
    end
    if c.single_freq_atc && ~c.release_first
        error("retune:inputsWorkbook", "workbook_plans: plan %s needs release_first = true.", p);
    end
    if c.margin_mhz > 0
        check_margin(p, c, ps, cases, pairs, as_text(fullfile(config_dir, "run_settings_rev1.csv")));
    end
end
end

function check_margin(p, c, ps, cases, pairs, run)
% The margin's link budget case is the base link budget at the screen's I/N.
k = zeros(0, 1);
if ~isempty(cases), k = find(strtrim(cases.case_id) == c.margin_case); end
if ~isscalar(k)
    error("retune:inputsWorkbook", "workbook_plans: plan %s has a margin from case %s, which link_budget_cases doesn't list once.", p, c.margin_case);
end
if str2double(cases.in_db(k)) ~= ps.workbook_screen_in_db || ismissing(cases.in_db(k)) || c.margin_mhz ~= ps.workbook_margin_mhz
    error("retune:inputsWorkbook", "workbook_plans: plan %s has a margin of %g MHz from case %s; workbook_margin_mhz must be the same, and the case's in_db must be workbook_screen_in_db.", ...
        p, c.margin_mhz, c.margin_case);
end
wx = pairs.tx_type == "WSR-88D" | pairs.rx_type == "WSR-88D";     % the pairs a case's percentile covers (write_case_config_rev1)
if str2double(cases.itm_reliability_pct(k)) ~= str2double(run.value(run.setting == "itm_reliability_pct")) || ...
        any(str2double(pairs.mac_percentile_pct(wx)) ~= str2double(cases.mac_pct_nexrad_end(k)))
    error("retune:inputsWorkbook", "workbook_plans: plan %s has a margin from case %s, whose ITM reliability or gain percentile isn't the baseline link budget's.", p, c.margin_case);
end
end

function c = read_settings(T, p)
% As the solver reads them: same defaults, spellings and checks.
f = string(tempname) + ".csv";
done = onCleanup(@() delete(f));
writetable(T(:, ["setting", "value"]), f);
try
    c = read_cpsat_settings_rev1([], f);
catch e
    error("retune:inputsWorkbook", "workbook_plans: the CP-SAT settings of plan %s don't work: %s", p, e.message);
end
end

function T = as_text(f)
o = detectImportOptions(f, Delimiter=",", VariableNamingRule="preserve");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
T = readtable(f, setvartype(o, "string"));
end

function T = overlay(T, r)
% The scenario row's CP-SAT settings over the base sheet's; blanks keep it.
own = ["scenario", "group", "label", "source", "lb_case", "ceiling_mhz", "add_mhz", "looser"];     % retune_scenarios_rev1's columns
for f = setdiff(string(r.Properties.VariableNames), own)
    v = cell_text(r, f);
    if v == "", continue, end
    k = T.setting == f;
    if any(k)
        T.value(k) = v;
    else
        T = [T; table(f, v, VariableNames=["setting", "value"])]; %#ok<AGROW> a few rows
    end
end
end

function v = cell_text(r, f)
v = "";
if ismember(f, string(r.Properties.VariableNames))
    v = strtrim(fillmissing(string(r.(f)), "constant", ""));
end
end
