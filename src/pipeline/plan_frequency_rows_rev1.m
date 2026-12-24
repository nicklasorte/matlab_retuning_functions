function F = plan_frequency_rows_rev1(app, gmf, run_dir)
%plan_frequency_rows_rev1  Today's and the plan's frequency of every step 1 record.
%
%   F = plan_frequency_rows_rev1(app, gmf, run_dir) reads the plan of a
%   step 3 run folder (plan_<run>.csv) and returns one row per record of
%   gmf, in its order: gmf_serial, current_freq_mhz, new_freq_mhz (NaN for
%   a released record), change_mhz, status ("Retuned", "Stays" or
%   "Released"), and switch_wave (NaN unless the record retunes).
%   A record is released when the plan marks it so or lists it in
%   released_serials.
%
%   Errors: retune:workbook (no plan; a record that is in the plan twice,
%   in neither list, or not in gmf; a frequency today that differs from
%   gmf; a planned record with no new frequency).
%
%   Built-ins: detectImportOptions, readtable, split, ismember.
arguments
    app %#ok<INUSA> headless-first signature
    gmf table
    run_dir (1, 1) string
end
[~, run] = fileparts(run_dir);
pf = fullfile(run_dir, "plan_" + run + ".csv");
if ~isfile(pf)
    error("retune:workbook", "No plan file: %s", pf);
end
o = detectImportOptions(pf, Delimiter=",");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
miss = setdiff(["radar_id", "current_freq_mhz", "new_freq_mhz", "released_serials", "released", "switch_wave"], string(o.VariableNames), "stable");
if ~isempty(miss)
    error("retune:workbook", "%s needs columns %s.", pf, strjoin(miss, ", "));
end
o = setvartype(o, ["radar_id", "released_serials"], "string");
o = setvartype(o, ["current_freq_mhz", "new_freq_mhz", "released", "switch_wave"], "double");
P = readtable(pf, o);
id = string(gmf.gmf_serial);
rs = P.released_serials;
rs = rs(~ismissing(rs) & rs ~= "");
if ~isempty(rs)
    rs = split(strjoin(rs, ";"), ";");
end
listed = [P.radar_id; rs];
if numel(unique(listed)) ~= numel(listed)
    error("retune:workbook", "%s lists a record twice.", pf);
end
% A partner that step 1 merged into a record isn't a step 1 record itself.
[in_plan, k] = ismember(id, P.radar_id);
rel = ismember(id, rs);
if ~all(ismember(P.radar_id, id)) || ~all(in_plan | rel)
    error("retune:workbook", "%s and the step 1 table hold different records: %d plan records aren't in step 1, %d step 1 records aren't in the plan.", ...
        pf, nnz(~ismember(P.radar_id, id)), nnz(~(in_plan | rel)));
end
n = numel(id);
new = NaN(n, 1);
wave = NaN(n, 1);
cur = gmf.gmf_freq_mhz;
if any(abs(P.current_freq_mhz(k(in_plan)) - cur(in_plan)) > 1e-6)
    error("retune:workbook", "%s has other frequencies today than the step 1 table.", pf);
end
rel(in_plan) = P.released(k(in_plan)) == 1;
on = ~rel;
new(on) = P.new_freq_mhz(k(on));
if any(isnan(new(on)))
    error("retune:workbook", "%s: %d records on the air have no new frequency.", pf, nnz(isnan(new(on))));
end
moved = on & abs(new - cur) > 1e-6;
wave(moved) = P.switch_wave(k(moved));
status = repmat("Stays", n, 1);
status(moved) = "Retuned";
status(rel) = "Released";
F = table(id, cur, new, new - cur, status, wave, ...
    VariableNames=["gmf_serial", "current_freq_mhz", "new_freq_mhz", "change_mhz", "status", "switch_wave"]);
end
