function S = retune_plan_interference_rev1(app, opts)
%retune_plan_interference_rev1  Write the I/N check of a finished step 3 run beside its plan.
%
%   S = retune_plan_interference_rev1(app, run_dir=..., eval_csv=...,
%   gmf_file=..., config_dir=...) runs plan_interference_check_rev1 on the
%   plan in run_dir (plan_<run>.csv, or plan_<run>_step2.csv when the
%   engine writes no full plan) with the link budget's evaluated pairs
%   (.csv or .csv.gz) and writes in run_dir:
%     plan_interference_<run>.csv          radar pairs above the criterion
%     plan_interference_radars_<run>.csv   every receiving radar
%     plan_interference_summary_<run>.csv  the counts, one row
%   and one line in run_summary.txt, after the separation check (a line
%   from an earlier call is replaced). It reports and never stops a run
%   for pairs above the criterion: a ceiling or a cap at today's
%   separation leaves such pairs by design.
%
%   Name-value options:
%     run_dir     step 3 run folder
%     eval_csv    evaluated pairs of the link budget the plan was solved
%                 with
%     gmf_file    step 1 table
%     config_dir  link budget configuration folder; the FDR curves come
%                 from it (fdr_type_pairs_rev1)
%     curves      the FDR curves themselves, instead of config_dir
%
%   S  the check's counts (struct)
%
%   Errors: retune:planInterference.
%
%   Built-ins: readtable, writetable, readlines, writelines.
arguments
    app
    opts.run_dir (1, 1) string
    opts.eval_csv (1, 1) string
    opts.gmf_file (1, 1) string
    opts.config_dir (1, 1) string = ""
    opts.curves table = table()
end
[~, run] = fileparts(opts.run_dir);
pf = fullfile(opts.run_dir, "plan_" + run + ".csv");
if ~isfile(pf)
    pf = fullfile(opts.run_dir, "plan_" + run + "_step2.csv");
end
ev_file = opts.eval_csv;
if ~isfile(ev_file) && isfile(ev_file + ".gz")
    ev_file = ev_file + ".gz";
end
for f = [pf, ev_file, opts.gmf_file]
    if ~isfile(f)
        error("retune:planInterference", "File not found: %s", f);
    end
end
curves = opts.curves;
if isempty(curves)
    if opts.config_dir == ""
        error("retune:planInterference", "Give config_dir or curves.");
    end
    [~, curves] = fdr_type_pairs_rev1([], load_link_budget_config_rev1([], opts.config_dir));
end
plan = read_cols(pf, "radar_id", "new_freq_mhz", "released");
gmf = read_cols(opts.gmf_file, ["gmf_serial", "site_id", "radar_type", "location_key", "family"], ["gmf_freq_mhz", "lat_deg", "lon_deg"], strings(1, 0));
ev = read_cols(ev_file, ["tx_serial", "rx_serial", "tx_type", "rx_type"], ["delta_f_calculated_mhz", "delta_f_current_mhz", ...
    "in_db", "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"], strings(1, 0));
edges = table();
ef = fullfile(opts.run_dir, "edges_" + run + ".csv");
if isfile(ef)
    edges = read_cols(ef, ["tx", "rx"], "required_mhz", "radar_capped");
end
[T, R, S] = plan_interference_check_rev1(app, plan, gmf, ev, curves, edges=edges);
writetable(T, fullfile(opts.run_dir, "plan_interference_" + run + ".csv"));
writetable(R, fullfile(opts.run_dir, "plan_interference_radars_" + run + ".csv"));
C = S; C.in_db = strjoin(string(S.in_db), ";");
writetable(struct2table(C), fullfile(opts.run_dir, "plan_interference_summary_" + run + ".csv"));

if S.n_above == 0
    txt = sprintf("MET by all %d radar pairs checked, at all %d radars", S.n_pairs_checked, S.n_radars);
else
    txt = sprintf("NOT MET at %d of %d radars (%d of %d radar pairs checked), by up to %.1f dB; against today's worst " + ...
        "record pair: %d better, %d the same, %d worse; why: no separation works %d, given today's separation %d, " + ...
        "given the ceiling %d, other cap %d, both stay on today's frequencies %d, closer than the separation given %d", S.n_radars_above, S.n_radars, S.n_above, ...
        S.n_pairs_checked, S.max_excess_db, S.n_better, S.n_same, S.n_worse, S.n_no_separation_works, S.n_todays_separation, ...
        S.n_ceiling, S.n_capped, S.n_both_stay, S.n_below_used);
end
line = "interference check (single-entry I/N at the planned frequencies, criterion " + strjoin(string(S.in_db), ", ") + ...
    " dB): " + txt + "; today " + S.n_above_today + " pairs at " + S.n_radars_above_today + " radars are above it";
sf = fullfile(opts.run_dir, "run_summary.txt");
L = strings(0, 1);
if isfile(sf)
    L = readlines(sf, EmptyLineRule="skip");
    L = L(~startsWith(L, "interference check"));
end
at = find(contains(L, "all_pass"), 1, "last");
if isempty(at), at = numel(L); end
writelines([L(1:at); line; L(at + 1:end)], sf);
end

function T = read_cols(f, text_cols, num_cols, optional)
% Only the named columns, text as text (serials keep leading zeros) and
% numbers as numbers, whatever the first rows hold.
if endsWith(f, ".gz")
    d = tempname; mkdir(d); c = onCleanup(@() rmdir(d, "s"));
    f = string(gunzip(f, d));
end
o = detectImportOptions(f, Delimiter=",");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
v = string(o.VariableNames);
optional = optional(ismember(optional, v));
cols = [text_cols, num_cols, optional];
miss = setdiff(cols, v, "stable");
if ~isempty(miss)
    error("retune:planInterference", "%s needs columns %s.", f, strjoin(miss, ", "));
end
o.SelectedVariableNames = cellstr(cols);
o = setvartype(o, cellstr(text_cols), "string");
o = setvartype(o, cellstr([num_cols, optional]), "double");
T = readtable(f, o);
end
