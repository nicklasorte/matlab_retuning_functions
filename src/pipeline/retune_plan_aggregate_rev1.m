function S = retune_plan_aggregate_rev1(app, opts)
%retune_plan_aggregate_rev1  Write the aggregate I/N check of a finished step 3 run beside its plan.
%
%   S = retune_plan_aggregate_rev1(app, Name=Value) runs
%   plan_aggregate_check_rev1 on the plan in run_dir with the link
%   budget's evaluated pairs and the saved path loss at reliability_pct,
%   and writes in run_dir:
%     plan_aggregate_radars_<run>.csv   every receiving radar
%     plan_aggregate_summary_<run>.csv  the counts, one row
%   It reports only: no frequency or separation changes, and it never
%   stops a run for a radar above the level. No propagation runs.
%
%   Name-value options:
%     run_dir          step 3 run folder (plan_<run>.csv, or
%                      plan_<run>_step2.csv when there's no full plan)
%     eval_csv         evaluated pairs (.csv or .csv.gz) of the link
%                      budget the plan was solved with
%     gmf_file         step 1 table
%     pathloss         table: tx_serial, rx_serial, pathloss_db (the value
%                      in the link budget), and pathloss_db_r<p>, for
%                      example from read_split_csv_rev1
%     reliability_pct  p, the path loss reliability to add up
%     level_db         aggregate I/N level, dB
%     curves           FDR curves (fdr_type_pairs_rev1)
%     duty             table: radar_type, duty
%     write            false returns S and writes nothing (true)
%
%   S  the check's counts, with reliability_pct and the rows (field rows)
%
%   Errors: retune:planAggregate.
%
%   Built-ins: readtable, writetable, gunzip, ismember.
arguments
    app
    opts.run_dir (1, 1) string
    opts.eval_csv (1, 1) string
    opts.gmf_file (1, 1) string
    opts.pathloss table
    opts.reliability_pct (1, 1) double {mustBePositive}
    opts.level_db (1, 1) double
    opts.curves table
    opts.duty table
    opts.write (1, 1) logical = true
end
for f = ["run_dir", "eval_csv", "gmf_file", "pathloss", "reliability_pct", "level_db", "curves", "duty"]
    if ~isfield(opts, f)
        error("retune:planAggregate", "Give %s.", f);
    end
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
        error("retune:planAggregate", "File not found: %s", f);
    end
end
col = "pathloss_db_r" + opts.reliability_pct;
miss = setdiff(["tx_serial", "rx_serial", "pathloss_db", col], string(opts.pathloss.Properties.VariableNames), "stable");
if ~isempty(miss)
    error("retune:planAggregate", "The path loss table needs columns %s.", strjoin(miss, ", "));
end
plan = read_cols(pf, "radar_id", "new_freq_mhz", "released");
gmf = read_cols(opts.gmf_file, ["gmf_serial", "site_id", "radar_type", "location_key", "family", "not_simultaneous_group"], strings(1, 0), strings(1, 0));
ev = read_cols(ev_file, ["tx_serial", "rx_serial", "tx_type", "rx_type"], ["i_n_no_fdr_db", "fdr_current_db"], strings(1, 0));
ev = ev(isfinite(ev.i_n_no_fdr_db), :);
pk = string(opts.pathloss.tx_serial) + "|" + string(opts.pathloss.rx_serial);
if numel(unique(pk)) < numel(pk)
    error("retune:planAggregate", "The path loss table lists a pair more than once.");
end
[have, k] = ismember(ev.tx_serial + "|" + ev.rx_serial, pk);
ev.pathloss_change_db = NaN(height(ev), 1);
ev.pathloss_change_db(have) = opts.pathloss.(col)(k(have)) - opts.pathloss.pathloss_db(k(have));

[R, S] = plan_aggregate_check_rev1(app, plan, gmf, ev, opts.curves, opts.duty, opts.level_db);
S.reliability_pct = opts.reliability_pct;
if opts.write
    writetable(R, fullfile(opts.run_dir, "plan_aggregate_radars_" + run + ".csv"));
    writetable(struct2table(S), fullfile(opts.run_dir, "plan_aggregate_summary_" + run + ".csv"));
end
S.rows = R;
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
    error("retune:planAggregate", "%s needs columns %s.", f, strjoin(miss, ", "));
end
o.SelectedVariableNames = cellstr(cols);
o = setvartype(o, cellstr(text_cols), "string");
o = setvartype(o, cellstr([num_cols, optional]), "double");
T = readtable(f, o);
end
