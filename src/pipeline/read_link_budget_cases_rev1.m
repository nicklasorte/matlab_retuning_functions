function c = read_link_budget_cases_rev1(app, file, in_floor_db)
%read_link_budget_cases_rev1  Read and check the link budget cases (one row per case).
%
%   c = read_link_budget_cases_rev1(app, file, in_floor_db) reads the
%   link_budget_cases sheet (unpacked as CSV): case_id, itm_reliability_pct,
%   mac_pct_nexrad_end (mutual antenna gain percentile for every pair with
%   a WSR-88D end; ATC-to-ATC pairs keep the synchronized gain), in_db (one
%   I/N criterion for every pair, dB; blank for the pair inputs' values),
%   source. Every case is evaluated from one step 2 run
%   (retune_step2_cases_rev1).
%
%   Errors: retune:linkBudgetCases (missing column, a case_id twice or not
%   made of letters, digits, _ and -, a reliability or percentile not
%   strictly between 0 and 100, an I/N below in_floor_db).
%
%   Built-ins: detectImportOptions, setvartype, readtable, str2double.
arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    file (1, 1) string
    in_floor_db (1, 1) double
end
o = detectImportOptions(file, Delimiter=",");
o = setvartype(o, "string");
T = readtable(file, o);
need = ["case_id", "itm_reliability_pct", "mac_pct_nexrad_end", "in_db", "source"];
miss = setdiff(need, string(T.Properties.VariableNames));
if ~isempty(miss)
    error("retune:linkBudgetCases", "link_budget_cases needs columns: %s.", strjoin(miss, ", "));
end
id = strtrim(T.case_id);
if any(ismissing(id)) || any(~matches(id, regexpPattern("[A-Za-z0-9_\-]+")))
    error("retune:linkBudgetCases", "case_id must be letters, digits, _ and - only.");
end
if numel(unique(id)) ~= numel(id)
    error("retune:linkBudgetCases", "A case_id is listed twice.");
end
rel = str2double(T.itm_reliability_pct);
mac = str2double(T.mac_pct_nexrad_end);
ind = str2double(T.in_db);
if any(~(rel > 0 & rel < 100))
    error("retune:linkBudgetCases", "itm_reliability_pct must be above 0 and below 100.");
end
if any(~(mac > 0 & mac < 100))
    error("retune:linkBudgetCases", "mac_pct_nexrad_end must be above 0 and below 100.");
end
if any(ind < in_floor_db)
    error("retune:linkBudgetCases", "in_db below the %g dB floor in case(s) %s.", in_floor_db, strjoin(id(ind < in_floor_db), ", "));
end
c = table(id, rel, mac, ind, fillmissing(T.source, "constant", ""), ...
    VariableNames=["case_id", "itm_reliability_pct", "mac_pct_nexrad_end", "in_db", "source"]);
end
