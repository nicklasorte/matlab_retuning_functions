function c = read_link_budget_cases_rev1(app, file, in_floor_db)
%read_link_budget_cases_rev1  Read and check the link budget cases (one row per case).
%
%   c = read_link_budget_cases_rev1(app, file, in_floor_db) reads the
%   link_budget_cases sheet (unpacked as CSV): case_id, itm_reliability_pct,
%   mac_pct_nexrad_end (mutual antenna gain percentile for every pair with
%   a WSR-88D end; ATC-to-ATC pairs keep the synchronized gain), in_db (one
%   I/N criterion for every pair, dB; blank for the pair inputs' values),
%   source, and optionally purpose: "criterion" (blank or no column) or
%   "screen". A screen case only finds best-effort margin pairs
%   (cpsat_margin_rows_rev1) and is never planned against, so its I/N may
%   go below in_floor_db. Every case is evaluated from one step 2 run
%   (retune_step2_cases_rev1).
%
%   Errors: retune:linkBudgetCases (missing column; a case_id twice,
%   letter case ignored, not made of letters, digits, _ and -, or a
%   reserved Windows name; a reliability or percentile not strictly between
%   0 and 100, or a reliability with no exact column name; an in_db that
%   isn't a finite number or empty; an I/N below in_floor_db in a case
%   that isn't a screen case; a purpose other than criterion or screen).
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
if numel(unique(lower(id))) ~= numel(id)
    % Folders are named by case_id; macOS and Windows ignore letter case
    % (red team RT-04).
    error("retune:linkBudgetCases", "A case_id is listed twice (letter case ignored).");
end
reserved = ["CON", "PRN", "AUX", "NUL", "COM" + (1:9), "LPT" + (1:9)];
if any(ismember(upper(id), reserved))
    error("retune:linkBudgetCases", "case_id can't be a reserved Windows name: %s.", strjoin(id(ismember(upper(id), reserved)), ", "));
end
rel = str2double(T.itm_reliability_pct);
mac = str2double(T.mac_pct_nexrad_end);
raw = strtrim(T.in_db);
blank = ismissing(raw) | raw == "";
ind = str2double(raw);
if any(~blank & ~isfinite(ind))
    % Only an empty cell means "keep each pair's I/N" (red team RT-02).
    error("retune:linkBudgetCases", "in_db must be a number or empty: case(s) %s.", strjoin(id(~blank & ~isfinite(ind)), ", "));
end
ind(blank) = NaN;
if any(~(rel > 0 & rel < 100))
    error("retune:linkBudgetCases", "itm_reliability_pct must be above 0 and below 100.");
end
if any(~(mac > 0 & mac < 100))
    error("retune:linkBudgetCases", "mac_pct_nexrad_end must be above 0 and below 100.");
end
rel_column_names_rev1(unique(rel)');    % every reliability must have an exact column name (red team RT-05)
purpose = repmat("criterion", numel(id), 1);
if ismember("purpose", string(T.Properties.VariableNames))
    p = lower(strtrim(fillmissing(T.purpose, "constant", "")));
    p(p == "") = "criterion";
    if any(~ismember(p, ["criterion", "screen"]))
        error("retune:linkBudgetCases", "purpose must be criterion, screen, or blank: case(s) %s.", ...
            strjoin(id(~ismember(p, ["criterion", "screen"])), ", "));
    end
    purpose = p;
end
low = ind < in_floor_db & purpose ~= "screen";
if any(low)
    error("retune:linkBudgetCases", "in_db below the %g dB floor in case(s) %s (only a screen case may go below it).", ...
        in_floor_db, strjoin(id(low), ", "));
end
% Optional column cap_at_gmf_separation (Nick, December 18, 2026: a case
% that uses only the calculated separation): true or false sets the link
% budget run setting for that case; blank keeps the run setting.
cap = repmat("", numel(id), 1);
if ismember("cap_at_gmf_separation", string(T.Properties.VariableNames))
    cap = lower(strtrim(fillmissing(T.cap_at_gmf_separation, "constant", "")));
    if any(~ismember(cap, ["", "true", "false"]))
        error("retune:linkBudgetCases", "cap_at_gmf_separation must be true, false, or blank: case(s) %s.", ...
            strjoin(id(~ismember(cap, ["", "true", "false"])), ", "));
    end
end
c = table(id, rel, mac, ind, fillmissing(T.source, "constant", ""), purpose, cap, ...
    VariableNames=["case_id", "itm_reliability_pct", "mac_pct_nexrad_end", "in_db", "source", "purpose", "cap_at_gmf_separation"]);
end
