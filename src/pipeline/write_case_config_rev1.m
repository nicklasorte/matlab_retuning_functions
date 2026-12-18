function write_case_config_rev1(app, config_dir, out_dir, c)
%write_case_config_rev1  Copy the link budget configuration with one case's values.
%
%   write_case_config_rev1(app, config_dir, out_dir, c) copies every CSV
%   in config_dir to out_dir and changes only:
%     pair_inputs_rev1.csv   mac_percentile_pct on every pair with a
%                            WSR-88D end (c.mac_pct_nexrad_end), and in_db
%                            on every pair (c.in_db; NaN keeps each pair's)
%     run_settings_rev1.csv  itm_reliability_pct (c.itm_reliability_pct);
%                            for a screen case (c.purpose = "screen",
%                            read_link_budget_cases_rev1) with c.in_db below
%                            in_floor_db, in_floor_db = c.in_db, so its
%                            config loads (a screen case is never planned
%                            against); cap_at_gmf_separation
%                            (c.cap_at_gmf_separation, when not blank)
%   c is one row of read_link_budget_cases_rev1. Other values are copied as
%   text, unchanged.
%
%   Errors: retune:linkBudgetCases (missing file or setting; a case in_db
%   with run setting in_mode two_level).
%
%   Built-ins: copyfile, detectImportOptions/setvartype (text), compose.
arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    config_dir (1, 1) string
    out_dir (1, 1) string
    c table
end
if ~isfolder(out_dir), mkdir(out_dir); end
f = dir(fullfile(config_dir, "*.csv"));
for k = 1:numel(f)
    copyfile(fullfile(f(k).folder, f(k).name), fullfile(out_dir, f(k).name));
end
pf = fullfile(out_dir, "pair_inputs_rev1.csv");
rf = fullfile(out_dir, "run_settings_rev1.csv");
if ~isfile(pf) || ~isfile(rf)
    error("retune:linkBudgetCases", "The configuration needs pair_inputs_rev1.csv and run_settings_rev1.csv.");
end
r = as_text(rf);
im = find(r.setting == "in_mode", 1);
if ~isempty(im) && strtrim(r.value(im)) == "two_level" && isfinite(c.in_db)
    % Two-level mode reads in_on_tune_db and in_off_tune_db, so a case in_db
    % would change the screen only (red team RT-07).
    error("retune:linkBudgetCases", "Case %s sets in_db, but in_mode is two_level; leave in_db empty or use single.", c.case_id);
end
p = as_text(pf);
nex = p.tx_type == "WSR-88D" | p.rx_type == "WSR-88D";
p.mac_percentile_pct(nex) = compose("%.15g", c.mac_pct_nexrad_end);    % 15 digits: 99.999999999 stays (red team RT-05)
if isfinite(c.in_db)
    p.in_db(:) = compose("%.15g", c.in_db);
end
writetable(p, pf);
k = find(r.setting == "itm_reliability_pct");
if numel(k) ~= 1
    error("retune:linkBudgetCases", "run_settings must have itm_reliability_pct once.");
end
r.value(k) = compose("%.15g", c.itm_reliability_pct);
if ismember("purpose", string(c.Properties.VariableNames)) && c.purpose == "screen" && isfinite(c.in_db)
    kf = find(r.setting == "in_floor_db");
    if isscalar(kf) && c.in_db < str2double(r.value(kf))
        r.value(kf) = compose("%.15g", c.in_db);
    end
end
if ismember("cap_at_gmf_separation", string(c.Properties.VariableNames)) && strlength(c.cap_at_gmf_separation) > 0
    % Nick, December 18, 2026: a case that uses only the calculated
    % separation sets the link budget's GMF cap off.
    kc = find(r.setting == "cap_at_gmf_separation");
    if numel(kc) ~= 1
        error("retune:linkBudgetCases", "Case %s sets cap_at_gmf_separation, but run_settings doesn't have it once.", c.case_id);
    end
    r.value(kc) = c.cap_at_gmf_separation;
end
writetable(r, rf);
end

function T = as_text(f)
o = detectImportOptions(f, Delimiter=",");
o = setvartype(o, "string");
T = readtable(f, o);
end
