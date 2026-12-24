function check_workbook_settings_rev1(app, ps, base, scen, cases)
%check_workbook_settings_rev1  Stop early when the workbook settings can't give a workbook.
%
%   check_workbook_settings_rev1(app, ps, base, scen, cases) checks the
%   workbook_* rows of the pipeline settings ps
%   (retune_pipeline_settings_rev1) against the plans they name, before
%   any step runs. Nothing to check when ps.workbook_plans is empty.
%     base   CP-SAT settings sheet (setting, value; text)
%     scen   scenarios sheet (text; may be empty)
%     cases  link_budget_cases sheet (case_id, in_db; text; may be empty)
%
%   The workbook has one link budget sheet for every plan it shows, so:
%   - the run solves with CP-SAT on calculated separations, with gmf_cap
%     record or radar, and every step runs
%   - every named scenario is in the sheet, runs, and keeps the base
%     separation rule and link budget
%   - a plan with a margin takes it from a case at ps.workbook_screen_in_db
%     and has the size ps.workbook_margin_mhz
%   - a radar that drops to one frequency releases the other first
%     (release_first), so a record is either in the plan or released
%   - Excel takes the sheet names, and each group rule is family/agency
%
%   Errors: retune:inputsWorkbook.
%
%   Built-ins: ismember, str2double.
arguments
    app %#ok<INUSA> headless-first signature
    ps (1, 1) struct
    base table
    scen table
    cases table
end
if isempty(ps.workbook_plans), return, end
base.setting = strtrim(base.setting);
base.value = strtrim(fillmissing(base.value, "constant", ""));
if ps.step3_engine ~= "cpsat" || ps.stop_after_step == 2 || value(base, "separation") ~= "calculated" || value(base, "gmf_cap") == "radar_kept"
    error("retune:inputsWorkbook", "workbook_plans needs every step to run, step3_engine = cpsat, separation = calculated, and gmf_cap record or radar.");
end
s = ps.workbook_sheets(:);
if any(strlength(s) == 0 | strlength(s) > 31 | contains(s, ["\", "/", "?", "*", "[", "]", ":"])) || numel(unique(lower([s; "Link budget"]))) ~= numel(s) + 1
    error("retune:inputsWorkbook", "workbook_plans: sheet names need 1 to 31 characters, all different, not ""Link budget"", without \\ / ? * [ ] :.");
end
if any(count(ps.workbook_groups(:, 1), "/") ~= 1)
    error("retune:inputsWorkbook", "workbook_groups: each rule must be family/agency=group name.");
end
if strlength(ps.workbook_page_header) > 250
    error("retune:inputsWorkbook", "workbook_page_header is longer than 250 characters.");
end
for p = ps.workbook_plans(:)'
    T = base;
    if p ~= "final"
        k = zeros(0, 1);
        if ps.run_scenarios && ~isempty(scen), k = find(strtrim(scen.scenario) == p); end
        if ~isscalar(k)
            error("retune:inputsWorkbook", "workbook_plans names %s, which this run doesn't solve (setting run_scenarios, inputs sheet scenarios).", p);
        end
        r = scen(k, :);
        T = overlay(base, r);
        for f = ["separation", "calculated_ceiling_mhz", "gmf_cap", "gmf_cap_from_mhz"]
            if ~same(value(T, f), value(base, f))
                error("retune:inputsWorkbook", "workbook_plans: scenario %s has its own %s; the workbook shows the baseline's separations.", p, f);
            end
        end
        if cell_text(r, "lb_case") ~= "" || isfinite(str2double(cell_text(r, "ceiling_mhz"))) || str2double(cell_text(r, "add_mhz")) > 0
            error("retune:inputsWorkbook", "workbook_plans: scenario %s has its own link budget (lb_case, ceiling_mhz or add_mhz).", p);
        end
    end
    if lower(value(T, "single_freq_atc")) == "true" && lower(value(T, "release_first")) ~= "true"
        error("retune:inputsWorkbook", "workbook_plans: plan %s needs release_first = true.", p);
    end
    m = str2double(value(T, "margin_mhz"));
    if m > 0
        level = NaN;
        if ~isempty(cases), level = str2double(cases.in_db(strtrim(cases.case_id) == value(T, "margin_case"))); end
        if ~isequal(level, ps.workbook_screen_in_db) || m ~= ps.workbook_margin_mhz
            error("retune:inputsWorkbook", "workbook_plans: plan %s has a margin of %g MHz from case %s; workbook_margin_mhz must be the same, and the case's in_db must be workbook_screen_in_db.", ...
                p, m, value(T, "margin_case"));
        end
    end
end
end

function T = overlay(T, r)
% The scenario row's CP-SAT settings over the base sheet's; blanks keep it.
for f = string(r.Properties.VariableNames)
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

function v = value(T, f)
v = T.value(T.setting == f);
if isempty(v), v = ""; end
v = v(1);
end

function v = cell_text(r, f)
v = "";
if ismember(f, string(r.Properties.VariableNames))
    v = strtrim(fillmissing(string(r.(f)), "constant", ""));
end
end

function tf = same(a, b)
x = str2double([a, b]);
tf = lower(a) == lower(b) || (all(isfinite(x)) && x(1) == x(2));
end
