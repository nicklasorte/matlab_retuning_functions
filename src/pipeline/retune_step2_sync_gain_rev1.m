function out_csv = retune_step2_sync_gain_rev1(app, env, opts)
%retune_step2_sync_gain_rev1  Step 2: worst-case gain for pairs of radars that rotate in step.
%
%   out_csv = retune_step2_sync_gain_rev1(app, env, run_id=...,
%   out_folder=..., cache_dir=..., sync_types=..., off_axis_deg=...,
%   nexrad_pattern=..., el_step_deg=..., el_pad_deg=..., el_round_deg=...,
%   variant=..., check_type=..., check_dbi=...) reads step2_mag_<run_id>.csv
%   (retune_step2_gain_rev1, independent rotation). For every pair whose
%   two ends are both in sync_types, it replaces mag_dbi with the worst
%   case over off_axis_deg from mag_sync_type_pairs_rev1
%   (matlab_retuning_linkbudget); no percentile. Other pairs keep the
%   independent value. Writes step2_mag_<run_id>_<variant>.csv with a
%   mac_method column.
%
%   The gain tables come from the cache that retune_step2_gain_rev1 built
%   (same grid and pattern settings). Check: at 0 deg takeoff and exactly
%   180 deg off axis, check_type to check_type must give check_dbi
%   (within 0.1 dB; NaN skips the check).
%
%   env: deps (pinned commits).
%
%   Built-ins: load, ismember, groupsummary.

arguments (Input)
    app
    env (1, 1) struct
    opts.run_id (1, 1) string
    opts.out_folder (1, 1) string
    opts.cache_dir (1, 1) string
    opts.sync_types (:, 1) string
    opts.off_axis_deg (1, 2) double
    opts.nexrad_pattern (1, 1) string
    opts.el_step_deg (1, 1) double {mustBePositive}
    opts.el_pad_deg (1, 1) double {mustBeNonnegative}
    opts.el_round_deg (1, 1) double {mustBePositive}
    opts.variant (1, 1) string
    opts.check_type (1, 1) string
    opts.check_dbi (1, 1) double
end
arguments (Output)
    out_csv {mustBeText, mustBeNonempty, mustBeFile}    % the files this step wrote
end

run_id = opts.run_id;
mag_csv = fullfile(opts.out_folder, "step2_mag_" + run_id + ".csv");
pl_csv = fullfile(opts.out_folder, "step2_pathloss_" + run_id + ".csv");
if ~isfile(mag_csv) || ~isfile(pl_csv)
    error("retune:linkBudgetInput", "Run %s needs step2_pathloss and step2_mag files.", run_id);
end
diary(fullfile(opts.out_folder, "step2_mag_log_" + run_id + "_" + opts.variant + ".txt"));
cleanup = onCleanup(@() diary("off"));

q = read_split_csv_rev1(app, mag_csv);
p = read_split_csv_rev1(app, pl_csv);
mag_commit = env.deps.ref(env.deps.name == "mutual_antenna_gain");
[~, el_grid_deg] = retune_gain_grid_rev1(p, opts.el_step_deg, opts.el_pad_deg);
types = opts.sync_types;
T = cell(numel(types), 1);
for k = 1:numel(types)    % a few radar types; built-ins considered: none
    file = retune_gain_table_file_rev1(opts.cache_dir, mag_commit, types(k), opts.nexrad_pattern, el_grid_deg);
    if ~isfile(file)
        error("retune:linkBudgetInput", "No cached gain table for %s (%s); run the gain step first.", types(k), file);
    end
    s = load(file, "Tk");
    T{k} = s.Tk;
end
tables = table(types, T, VariableNames=["type", "T"]);

if isfinite(opts.check_dbi)
    c = mag_sync_type_pairs_rev1(app, table(opts.check_type, opts.check_type, 0, 0, ...
        VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg"]), tables, el_round_deg=0, off_axis_deg=[180 180]);
    fprintf("Check, %s to %s at 0 deg, 180 deg off axis: %.2f dBi (expected %.2f)\n", opts.check_type, opts.check_type, c, opts.check_dbi);
    if abs(c - opts.check_dbi) > 0.1
        error("retune:magSync", "Synchronized gain check failed: %.2f dBi, expected %.2f dBi.", c, opts.check_dbi);
    end
end

is_sync = ismember(q.tx_type, types) & ismember(q.rx_type, types);
[m, lookup] = mag_sync_type_pairs_rev1(app, q(is_sync, :), tables, el_round_deg=opts.el_round_deg, off_axis_deg=opts.off_axis_deg);
fprintf("Synchronized gain: %d pairs, %d unique angle pairs\n", nnz(is_sync), height(lookup));
q.mag_dbi(is_sync) = m;
q.mac_method = repmat("independent rotation (mag_pair_cdf_rev1)", height(q), 1);
q.mac_method(is_sync) = "synchronized rotation, worst case " + opts.off_axis_deg(1) + " to " + opts.off_axis_deg(2) + ...
    " deg off axis, no percentile (mag_sync_type_pairs_rev1)";
out_csv = fullfile(opts.out_folder, "step2_mag_" + run_id + "_" + opts.variant + ".csv");
write_split_csv_rev1(app, q, out_csv, groups=step2_split_groups_rev1(app, "mag", string(q.Properties.VariableNames)), ...
    parent_file=pl_csv, parent_keys=["tx", "rx"]);
write_table_atomic_rev1(lookup, fullfile(opts.out_folder, "step2_mag_lookup_" + run_id + "_" + opts.variant + ".csv"));
end
