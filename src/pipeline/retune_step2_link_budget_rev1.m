function [out_csv, eval_csv] = retune_step2_link_budget_rev1(app, env, opts)
%retune_step2_link_budget_rev1  Step 2: required separation for every directed record pair.
%
%   [out_csv, eval_csv] = retune_step2_link_budget_rev1(app, env,
%   radar_csv=..., config_dir=..., out_folder=..., run_id=..., states=...,
%   mag_variant=..., in_db_override=..., separation_ceiling_mhz=...,
%   in_kind=..., notes=...) joins the path loss table
%   (step2_pathloss_<run_id>.csv) and the gain table
%   (step2_mag_<run_id>[_<mag_variant>].csv) with the step 1 radar records
%   and the link budget configuration, computes the required frequency
%   separation for every directed record pair (required_separation_rev1),
%   and writes:
%
%     link_budget_<run_id><sfx>.csv            pairs above 0 MHz (and
%                                              unsolvable pairs), with
%                                              _run, _systems, and
%                                              _in_parameters companions
%     link_budget_<run_id><sfx>_evaluated.csv  every pair
%
%   sfx is _<mag_variant>, then _cap<ceiling> when separation_ceiling_mhz
%   is finite, then _in<value> (minus as m) when in_db_override is finite.
%   No row in the main CSV means 0 MHz. Every requirement above the
%   ceiling, and every unsolvable pair, becomes the ceiling;
%   delta_f_calculated_mhz keeps the calculated value. in_db_override sets
%   one I/N criterion for every type pair (the stage checks keep the
%   configured values). in_kind and notes are written on every row.
%
%   env: allowed_root (outputs must be under it), deps, code_commit.
%
%   Built-ins: readtable, ismember, outerjoin, isequaln.

arguments (Input)
    app
    env (1, 1) struct
    opts.radar_csv (1, 1) string
    opts.config_dir (1, 1) string
    opts.out_folder (1, 1) string
    opts.run_id (1, 1) string
    opts.states (1, :) string
    opts.mag_variant (1, 1) string
    opts.in_db_override (1, 1) double
    opts.separation_ceiling_mhz (1, 1) double
    opts.in_kind (1, 1) string
    opts.notes (1, 1) string
end
arguments (Output)
    out_csv {mustBeText, mustBeNonempty, mustBeFile}     % the link budget
    eval_csv {mustBeText, mustBeNonempty, mustBeFile}    % every evaluated pair
end

run_id = opts.run_id;
pathloss_csv = fullfile(opts.out_folder, "step2_pathloss_" + run_id + ".csv");
sfx = "";
if opts.mag_variant ~= ""
    sfx = "_" + opts.mag_variant;
end
mag_csv = fullfile(opts.out_folder, "step2_mag_" + run_id + sfx + ".csv");
if isfinite(opts.separation_ceiling_mhz)
    sfx = sfx + "_cap" + opts.separation_ceiling_mhz;    % output names only; the gain file has no ceiling
end
if isfinite(opts.in_db_override)
    sfx = sfx + "_in" + replace(string(opts.in_db_override), "-", "m");
end
if ~isfile(mag_csv)
    error("retune:linkBudgetInput", "No mutual antenna gain file for run %s; run the gain step first.", run_id);
end
diary(fullfile(opts.out_folder, "link_budget_log_" + run_id + sfx + ".txt"));
cleanup = onCleanup(@() diary("off"));
fprintf("Path loss: %s\nGain: %s\n", pathloss_csv, mag_csv);

radars = read_radar_table_rev1(app, opts.radar_csv);
pl = read_split_csv_rev1(app, pathloss_csv);    % whole tables, companions joined back
mg = read_split_csv_rev1(app, mag_csv);
cfg = load_link_budget_config_rev1(app, opts.config_dir);
deps = env.deps;

% Records the path loss run used: its tx and rx indexes refer to the radar
% table filtered the same way, so filter by the same states and check the
% serials match.
if ~isempty(opts.states)
    radars = radars(ismember(radars.state, opts.states), :);
end
% Stop on misaligned records (serials, both ends), a stale screen (any
% change to records, systems, pair inputs, settings, or dependencies), or
% gain computed at another percentile.
check_stage_inputs_rev1(app, pl, radars, cfg, deps, mag=mg);
cfg_stage = cfg;    % the configuration the screen was built with (stage checks)
if isfinite(opts.in_db_override)
    cfg.pairs.in_db(:) = opts.in_db_override;
    fprintf("I/N criterion override: %g dB for every type pair (stage checks use the configured values)\n", opts.in_db_override);
end

% Mutual antenna gain by (tx, rx).
[has_m, im] = ismember([pl.tx, pl.rx], [mg.tx, mg.rx], "rows");
pl.mag_dbi = NaN(height(pl), 1);
pl.mag_dbi(has_m) = mg.mag_dbi(im(has_m));
pl.pair_id = (1:height(pl))';
pl.tx_gmf_freq_mhz = radars.gmf_freq_mhz(pl.tx);
pl.rx_gmf_freq_mhz = radars.gmf_freq_mhz(pl.rx);

[otr, curves] = fdr_type_pairs_rev1(app, cfg);
[rows, evaluated] = required_separation_rev1(app, pl, cfg, curves, otr);
check_stage_inputs_rev1(app, pl, radars, cfg_stage, deps, evaluated_ids=evaluated.pair_id);    % coverage, one to one

% Identify each row's records (schema columns).
id = @(prefix, k) table(radars.gmf_serial(k), radars.city(k), radars.state(k), radars.radar_type(k), ...
    radars.family(k), radars.lat_deg(k), radars.lon_deg(k), radars.ant_height_m(k), ...
    VariableNames=prefix + ["gmf_serial", "city", "state", "radar_type", "family", "lat_deg", "lon_deg", "ant_height_m"]);
sys = cfg.systems;
[~, it] = ismember(rows.tx_type, sys.radar_type);
[~, ir] = ismember(rows.rx_type, sys.radar_type);
% Commits of the link budget code and the pipeline code (from setup, or
% from the build in a compiled app).
lb_commit = extractBefore(env.deps.commit(env.deps.name == "matlab_retuning_linkbudget") + "       ", 8);
gr_commit = extractBefore(env.code_commit + "       ", 8);
nr = height(rows);
config_version = extractBefore(stage_hash_rev1(cfg.systems, cfg.pairs, cfg.settings, struct(tx_mask=cfg.tx_mask, rx_sel=cfg.rx_sel)), 13);
[~, ipr] = ismember(rows.tx_type + "|" + rows.rx_type, cfg.pairs.tx_type + "|" + cfg.pairs.rx_type);
pl_model = repmat("itm_p2p", nr, 1);
pl_model(rows.category == "free_space") = "fspl";
pl_model(rows.category == "colocated" | rows.category == "cosited") = "none";
st_ = cfg.settings;
% Schema columns from the configuration and ITM settings.
cfg_cols = table(repmat(string(config_version), nr, 1), rows.tx, rows.rx, pl_model, ...
    repmat(st_.itm_reliability_pct, nr, 1), repmat(st_.itm_confidence_pct, nr, 1), repmat(string(st_.polarization), nr, 1), ...
    repmat(st_.ground_permittivity, nr, 1), repmat(st_.ground_conductivity_s_per_m, nr, 1), ...
    repmat("ITU-R P.452-16 N050 map at the path midpoint", nr, 1), repmat(string(st_.itm_radio_climate), nr, 1), ...
    repmat("matlab_itm auto: USGS 3DEP 1 arc-second, Copernicus GLO-30 where 3DEP has no data", nr, 1), ...
    sys.antenna_model(it), sys.scan_rate_rpm(it), sys.antenna_model(ir), sys.scan_rate_rpm(ir), ...
    repmat(string(st_.mag_method), nr, 1), "tx_mask:" + rows.tx_type, sys.rx_bw_mhz(ir), sys.rx_nf_db(ir), ...
    "rx_sel:" + rows.rx_type, "fdr:" + rows.tx_type + "|" + rows.rx_type, cfg.pairs.source(ipr), sys.pair_offset_rule(it), ...
    repmat(opts.notes, nr, 1), ...
    VariableNames=["config_version", "tx_index", "rx_index", "pathloss_model", "itm_reliability_pct", ...
    "itm_confidence_pct", "itm_polarization", "itm_permittivity", "itm_conductivity_s_per_m", "itm_refractivity_n", ...
    "itm_climate", "terrain_source", "tx_ant_model", "tx_scan_rate_rpm", "rx_ant_model", "rx_scan_rate_rpm", ...
    "mac_method", "tx_emission_curve_id", "rx_bandwidth_mhz", "rx_noise_figure_db", "rx_selectivity_curve_id", ...
    "fdr_curve_id", "in_source", "pair_offset_rule", "notes"]);
out = [table(repmat(run_id, nr, 1), repmat(lb_commit, nr, 1), repmat(gr_commit, nr, 1), ...
    VariableNames=["run_id", "code_commit", "script_commit"]), rows(:, ["pair_id", "category", "basis"]), cfg_cols, ...
    id("tx_", rows.tx), id("rx_", rows.rx), ...
    rows(:, intersect(["distance_km", "az_tx_deg", "az_rx_deg", "se_limit_km", "rpl_db", "pathloss_db", ...
    "elev_tx_deg", "elev_rx_deg", "mag_dbi", "mac_percentile_pct", "in_db", "i_n_no_fdr_db", "otr_db", ...
    "icm_on_tune_db", "delta_f_required_mhz", "fdr_at_rfs_db", "i_n_at_rfs_db", "margin_at_rfs_db", ...
    "tx_gmf_freq_mhz", "rx_gmf_freq_mhz", "delta_f_current_mhz", "fdr_current_db", "i_n_current_db", ...
    "icm_current_db", "current_exceeds", "delta_f_calculated_mhz", "capped_at_gmf", "current_meets_calculated", "shortfall_mhz", "pair_offset_mhz", "screen_hash"], rows.Properties.VariableNames, "stable")), ...
    table(sys.tx_peak_power_dbm(it), sys.tx_loss_db(it), sys.mainbeam_gain_dbi(it), sys.rx_loss_db(ir), ...
    sys.rx_noise_dbm(ir), sys.mainbeam_gain_dbi(ir), repmat(cfg.settings.pathloss_freq_mhz, height(rows), 1), ...
    repmat(string(cfg.settings.fdr_kind), height(rows), 1), repmat(opts.in_kind, height(rows), 1), ...
    VariableNames=["tx_peak_power_dbm", "tx_loss_db", "tx_mainbeam_gain_dbi", "rx_loss_db", "rx_noise_dbm", ...
    "rx_mainbeam_gain_dbi", "pathloss_freq_mhz", "fdr_kind", "in_kind"])];
if ismember("mac_method", mg.Properties.VariableNames)    % variant gain file: method per pair
    [~, imm] = ismember([out.tx_index, out.rx_index], [mg.tx, mg.rx], "rows");
    has = imm > 0;
    out.mac_method(has) = mg.mac_method(imm(has));
end
out = renamevars(out, ["elev_tx_deg", "elev_rx_deg", "mag_dbi", "az_tx_deg", "az_rx_deg"], ...
    ["takeoff_tx_deg", "takeoff_rx_deg", "mac_dbi", "az_tx_to_rx_deg", "az_rx_to_tx_deg"]);

% Ceiling on the required separation (option): every requirement above it,
% and every unsolvable pair, becomes the ceiling; delta_f_calculated_mhz
% keeps the calculated value.
out.capped_at_ceiling = false(height(out), 1);
evaluated.capped_at_ceiling = false(height(evaluated), 1);
if isfinite(opts.separation_ceiling_mhz)
    c = opts.separation_ceiling_mhz;
    hit = out.delta_f_required_mhz > c | (isnan(out.delta_f_required_mhz) & out.basis == "icm_unsolvable");
    out.capped_at_ceiling = hit;
    out.delta_f_required_mhz(hit) = c;
    hit = evaluated.delta_f_required_mhz > c | (isnan(evaluated.delta_f_required_mhz) & evaluated.basis == "icm_unsolvable");
    evaluated.capped_at_ceiling = hit;
    evaluated.delta_f_required_mhz(hit) = c;
    fprintf("Separation ceiling %g MHz: %d directed rows capped\n", c, nnz(out.capped_at_ceiling));
end
out_csv = fullfile(opts.out_folder, "link_budget_" + run_id + sfx + ".csv");

% Values listed once, each in its own CSV beside the main one: _run (same on every row), _systems (one row per radar type),
% _in_parameters (one row per transmitter-receiver type pair). The main
% CSV keeps what changes from pair to pair, with the radar types as keys.
% join_constant_columns_rev1 rebuilds the full table; checked here.
run_cols = ["run_id", "code_commit", "script_commit", "config_version", "itm_reliability_pct", ...
    "itm_confidence_pct", "itm_polarization", "itm_permittivity", "itm_conductivity_s_per_m", ...
    "itm_refractivity_n", "itm_climate", "terrain_source", "pathloss_freq_mhz", "fdr_kind", "screen_hash", "notes"];
tx_cols = ["tx_family", "tx_ant_model", "tx_scan_rate_rpm", "tx_emission_curve_id", "pair_offset_rule", ...
    "tx_peak_power_dbm", "tx_loss_db", "tx_mainbeam_gain_dbi"];
rx_cols = ["rx_family", "rx_ant_model", "rx_scan_rate_rpm", "rx_bandwidth_mhz", "rx_noise_figure_db", ...
    "rx_selectivity_curve_id", "rx_noise_dbm", "rx_loss_db", "rx_mainbeam_gain_dbi"];
in_cols = ["mac_percentile_pct", "in_db", "in_kind", "in_source", "fdr_curve_id", "rpl_db"];
[slim, L_run] = split_constant_columns_rev1(app, out, strings(1, 0), run_cols);
[slim, L_tx] = split_constant_columns_rev1(app, slim, "tx_radar_type", tx_cols);
[slim, L_rx] = split_constant_columns_rev1(app, slim, "rx_radar_type", rx_cols);
[slim, L_in] = split_constant_columns_rev1(app, slim, ["tx_radar_type", "rx_radar_type"], in_cols);
back = join_constant_columns_rev1(app, slim, {L_run, L_tx, L_rx, L_in});
if ~isequaln(back(:, out.Properties.VariableNames), out)
    error("retune:splitColumns", "The split link budget doesn't rebuild the full table.");
end
systems = outerjoin(renamevars(L_tx, "tx_radar_type", "radar_type"), renamevars(L_rx, "rx_radar_type", "radar_type"), ...
    Keys="radar_type", MergeKeys=true);
[folder_, name_] = fileparts(out_csv);
write_table_atomic_rev1(L_run, fullfile(folder_, name_ + "_run.csv"));
write_table_atomic_rev1(systems, fullfile(folder_, name_ + "_systems.csv"));
write_table_atomic_rev1(L_in, fullfile(folder_, name_ + "_in_parameters.csv"));
fprintf("Main CSV: %d columns (of %d); run, systems (%d types), and I/N parameters (%d type pairs) listed once\n", ...
    width(slim), width(out), height(systems), height(L_in));
out = slim;
info = write_link_budget_csv_rev1(app, out, evaluated, out_csv, allowed_root=env.allowed_root);

eval_csv = replace(out_csv, ".csv", "_evaluated.csv");
fprintf("Link budget %s: %d evaluated pairs, %d rows above 0 MHz\n", run_id, info.n_evaluated, info.n_rows);
end
