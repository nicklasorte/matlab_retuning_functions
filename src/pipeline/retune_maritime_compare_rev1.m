function C = retune_maritime_compare_rev1(app, clean_csv, limits_csv, out_csv, opts)
%RETUNE_MARITIME_COMPARE_REV1 Pipeline stage: NEXRAD channel limits against today's GMF frequencies.
%   C = RETUNE_MARITIME_COMPARE_REV1(app, clean_csv, limits_csv, out_csv,
%   band_mhz=[lo hi]) reads the step 1 clean records (clean_gmf_<run>.csv,
%   the same file the link budget reads), keeps the NEXRAD family (record
%   id gmf_serial, current frequency gmf_freq_mhz), reads the per-record
%   forbidden channels (read_channel_limits_rev1; an optional case_id
%   column gives one set per case), and compares them
%   (maritime_compare_rev1). Writes out_csv (one row per case and NEXRAD
%   record) and <out>_summary.csv (records by case and status).
%
%   Name-value options:
%     band_mhz  [lo hi] NEXRAD channel band (MHz), required
%     plan_csv  a step 3 plan (radar_id, new_freq_mhz); adds the planned
%               frequency and whether it is forbidden ("" for none)
%     case_ids  cases to report (maritime_compare_rev1)
%
%   Errors: retune:limits (a limit for a record that isn't a NEXRAD record
%   of clean_csv; a plan without a NEXRAD record; and the errors of
%   read_channel_limits_rev1 and maritime_compare_rev1).
%   Built-ins: readtable, writetable, groupsummary.
arguments
    app
    clean_csv (1, 1) string {mustBeFile}
    limits_csv (1, 1) string {mustBeFile}
    out_csv (1, 1) string
    opts.band_mhz (1, 2) double {mustBeFinite}
    opts.plan_csv (1, 1) string = ""
    opts.case_ids (1, :) string = strings(1, 0)
end
io = detectImportOptions(clean_csv, Delimiter=",", TextType="string");
need = ["gmf_serial", "gmf_freq_mhz", "family"];
if ~all(ismember(need, string(io.VariableNames)))
    error("retune:limits", "%s needs columns %s.", clean_csv, strjoin(need, ", "));
end
io = setvartype(io, ["gmf_serial", "family"], "string");   % a serial like 917258 reads as a number
G = readtable(clean_csv, io);
G = G(G.family == "NEXRAD", :);
R = table(strtrim(G.gmf_serial), double(G.gmf_freq_mhz), VariableNames=["record_id", "current_freq_mhz"]);
L = read_channel_limits_rev1(app, limits_csv);
notnex = ~ismember(L.record_id, R.record_id);
if any(notnex)
    error("retune:limits", "%s: %d limit rows name records that aren't NEXRAD records of %s (first: %s).", ...
        limits_csv, nnz(notnex), clean_csv, L.record_id(find(notnex, 1)));
end
if opts.plan_csv ~= ""
    po = detectImportOptions(opts.plan_csv, Delimiter=",", TextType="string");
    po = setvartype(po, "radar_id", "string");
    P = readtable(opts.plan_csv, po);
    [ok, k] = ismember(R.record_id, strtrim(P.radar_id));
    if ~all(ok)
        error("retune:limits", "%s has no row for %d NEXRAD records (first: %s).", opts.plan_csv, nnz(~ok), R.record_id(find(~ok, 1)));
    end
    R.planned_freq_mhz = double(P.new_freq_mhz(k));
end
C = maritime_compare_rev1(app, R, L, band_mhz=opts.band_mhz, case_ids=opts.case_ids);
writetable(C, out_csv);
S = groupsummary(C, ["case_id", "status"]);
S.Properties.VariableNames(end) = "n_records";
writetable(S, replace(out_csv, ".csv", "_summary.csv"));
for k = unique(C.case_id, "stable")'
    q = C(C.case_id == k, :);
    retune_say_rev1(app, sprintf("maritime compare %s: %d NEXRAD records, %d must move, %d no channel, %d allowed today, %d no limit", ...
        k, height(q), nnz(q.status == "must move"), nnz(q.status == "no channel"), nnz(q.status == "allowed today"), nnz(q.status == "no limit")));
end
end
