function out = retune_workbook_rev1(app, opts)
%retune_workbook_rev1  Build the link budget and frequency workbook from a finished run's files.
%
%   out = retune_workbook_rev1(app, ...) reads the outputs of steps 1 to
%   3, computes the workbook's rows (link_budget_pair_rows_rev1), checks
%   them against every plan it shows (check_workbook_against_plan_rev1),
%   and writes the workbook (write_retune_workbook_rev1): a sheet
%   "Link budget" and one sheet per plan. No propagation and no solver
%   runs.
%
%   Name-value options (all required except the last three):
%     file          workbook to write (.xlsx); replaced if it exists
%     gmf_file      step 1 table
%     lb_file       link budget CSV; its _evaluated.csv (or .csv.gz) and
%                   _systems.csv sit beside it
%     gain_file     mutual antenna gain CSV of that link budget
%                   (read_split_csv_rev1 joins its path loss file)
%     config_dir    link budget configuration folder (FDR curves)
%     sheets        plan sheet names
%     run_dirs      step 3 run folder of each plan sheet
%     groups        n x 2: "family/agency" ("*": any) and the group shown
%     screen_in_db  only pairs above this I/N on one channel get a row
%     todays_pairs  optional; pairs that keep today's separation (link_budget_pair_rows_rev1)
%     ceiling_mhz, cap_from_mhz, margin_mhz   the plans' separation rule
%                   (link_budget_pair_rows_rev1)
%     states        only these states (as step 3 took them; empty: all)
%     check_plans   false skips the check against the plans (true)
%     page_header   text at the top of every printed page ("")
%
%   out  struct: file, n_pairs, n_margin_pairs (record pairs, either
%        direction), checks (one per plan: sheet, separations,
%        margin_pairs)
%
%   Errors: retune:workbook.
%
%   Built-ins: readtable, gunzip.
arguments
    app
    opts.file (1, 1) string
    opts.gmf_file (1, 1) string
    opts.lb_file (1, 1) string
    opts.gain_file (1, 1) string
    opts.config_dir (1, 1) string
    opts.sheets (1, :) string
    opts.run_dirs (1, :) string
    opts.groups (:, 2) string
    opts.screen_in_db (1, 1) double
    opts.ceiling_mhz (1, 1) double
    opts.cap_from_mhz (1, 1) double
    opts.margin_mhz (1, 1) double
    opts.states (1, :) string = string.empty(1, 0)
    opts.check_plans (1, 1) logical = true
    opts.page_header (1, 1) string = ""
    opts.todays_pairs (:, 2) string = strings(0, 2)
end
for f = ["file", "gmf_file", "lb_file", "gain_file", "config_dir", "sheets", "run_dirs", "groups", "screen_in_db", "ceiling_mhz", "cap_from_mhz", "margin_mhz"]
    if ~isfield(opts, f)
        error("retune:workbook", "Give %s.", f);
    end
end
if numel(opts.sheets) ~= numel(opts.run_dirs)
    error("retune:workbook", "Give one plan folder per plan sheet.");
end
base = extractBefore(opts.lb_file, strlength(opts.lb_file) - 3);
ev_file = base + "_evaluated.csv";
if ~isfile(ev_file), ev_file = ev_file + ".gz"; end
gmf = read_cols(opts.gmf_file, ["gmf_serial", "radar_type", "location_key", "family", "agency", "city", "state"], ...
    ["site_id", "lat_deg", "lon_deg", "ant_height_m", "gmf_freq_mhz"]);
ev = read_cols(ev_file, ["tx_serial", "rx_serial", "tx_type", "rx_type"], ["delta_f_calculated_mhz", "delta_f_current_mhz", ...
    "in_db", "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"]);
all_ids = gmf.gmf_serial;
if ~isempty(opts.states)
    gmf = gmf(ismember(gmf.state, opts.states), :);
end
sys = read_cols(base + "_systems.csv", "radar_type", ["tx_peak_power_dbm", "tx_loss_db", "tx_mainbeam_gain_dbi", ...
    "rx_bandwidth_mhz", "rx_noise_figure_db", "rx_noise_dbm", "rx_loss_db", "rx_mainbeam_gain_dbi"]);
if ~isfile(opts.gain_file)
    error("retune:workbook", "File not found: %s", opts.gain_file);
end
gain = read_split_csv_rev1([], opts.gain_file);
otr = fdr_type_pairs_rev1([], load_link_budget_config_rev1([], opts.config_dir));

opts.todays_pairs = listed_pairs_in_run_rev1(app, opts.todays_pairs, all_ids, gmf.gmf_serial, "retune:workbook");
T = link_budget_pair_rows_rev1(app, gmf, ev, gain, otr, sys, screen_in_db=opts.screen_in_db, ceiling_mhz=opts.ceiling_mhz, ...
    cap_from_mhz=opts.cap_from_mhz, margin_mhz=opts.margin_mhz, todays_pairs=opts.todays_pairs);
z = NaN(numel(opts.sheets), 1);
checks = table(opts.sheets(:), z, z, VariableNames=["sheet", "separations", "margin_pairs"]);
if opts.check_plans
    for k = 1:numel(opts.run_dirs)     % one plan per sheet
        n = check_workbook_against_plan_rev1(app, T, gmf, opts.run_dirs(k));
        checks.separations(k) = n.separations;
        checks.margin_pairs(k) = n.margin_pairs;
    end
end
write_retune_workbook_rev1(app, opts.file, gmf, T, opts.sheets, opts.run_dirs, groups=opts.groups, page_header=opts.page_header);
m = T(T.margin, :);
out = struct(file=opts.file, n_pairs=height(T), ...
    n_margin_pairs=height(unique(table(min_str(m.tx_serial, m.rx_serial), max_str(m.tx_serial, m.rx_serial)))), checks=checks);
end

function a = min_str(a, b)
s = b < a; a(s) = b(s);
end

function a = max_str(a, b)
s = b > a; a(s) = b(s);
end

function T = read_cols(f, text_cols, num_cols)
% Only the named columns; text as text, so serials keep leading zeros.
if ~isfile(f)
    error("retune:workbook", "File not found: %s", f);
end
if endsWith(f, ".gz")
    d = tempname; mkdir(d); c = onCleanup(@() rmdir(d, "s"));
    f = string(gunzip(f, d));
end
o = detectImportOptions(f, Delimiter=",");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
miss = setdiff([text_cols, num_cols], string(o.VariableNames), "stable");
if ~isempty(miss)
    error("retune:workbook", "%s needs columns %s.", f, strjoin(miss, ", "));
end
o.SelectedVariableNames = cellstr([text_cols, num_cols]);
o = setvartype(o, cellstr(text_cols), "string");
o = setvartype(o, cellstr(num_cols), "double");
T = readtable(f, o);
end
