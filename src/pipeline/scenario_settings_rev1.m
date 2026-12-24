function c = scenario_settings_rev1(app, base, row, name)
%scenario_settings_rev1  CP-SAT settings of one scenario, read as the solver reads them.
%
%   c = scenario_settings_rev1(app, base, row, name) puts the scenario's
%   cells over the baseline's settings and reads the result with
%   read_cpsat_settings_rev1.
%     base  CP-SAT settings sheet (setting and value, text; other columns
%           are ignored)
%     row   one row of the scenarios sheet (text), or an empty table for
%           the baseline; a blank cell keeps the baseline's value
%     name  for the error message
%
%   Errors: retune:inputsWorkbook (settings that don't read).
%
%   Built-ins: writetable to a temporary file, since the reader takes a
%   file.
arguments
    app %#ok<INUSA> headless-first signature
    base table
    row table
    name (1, 1) string
end
T = base(:, ["setting", "value"]);
T.setting = strtrim(T.setting);
T.value = strtrim(fillmissing(T.value, "constant", ""));
own = ["scenario", "group", "label", "source", "lb_case", "ceiling_mhz", "add_mhz", "looser"];     % retune_scenarios_rev1's columns
if height(row) > 0
    for f = setdiff(string(row.Properties.VariableNames), own)
        v = strtrim(fillmissing(string(row.(f)), "constant", ""));
        if v == "", continue, end
        k = T.setting == f;
        if any(k)
            T.value(k) = v;
        else
            T = [T; table(f, v, VariableNames=["setting", "value"])]; %#ok<AGROW> a few rows
        end
    end
end
f = string(tempname) + ".csv";
done = onCleanup(@() delete(f));
writetable(T, f);
try
    c = read_cpsat_settings_rev1([], f);
catch e
    error("retune:inputsWorkbook", "The CP-SAT settings of %s don't work: %s", name, replace(string(e.message), f, "the sheet"));
end
end
