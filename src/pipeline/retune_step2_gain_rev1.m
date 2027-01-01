function out_csv = retune_step2_gain_rev1(app, env, opts)
%retune_step2_gain_rev1  Step 2: mutual antenna gain for the ITM and free-space pairs, by radar-type pair.
%
%   out_csv = retune_step2_gain_rev1(app, env, pathloss_csv=...,
%   config_dir=..., types=..., models=..., nexrad_pattern=...,
%   el_step_deg=..., el_round_deg=..., el_pad_deg=..., cache_dir=...,
%   out_folder=...) builds one gain table per radar type with
%   gain_dist_table_rev1 (mutual_antenna_gain) and runs mag_type_pairs_rev1
%   at each type pair's mac_percentile_pct (pair inputs).
%
%   types(k) is a radar type and models(k) its antenna model in
%   nexrad_asr11_mag_rev1 (mutual_antenna_gain): "nexrad" (pattern
%   nexrad_pattern, every scan mode) or an ATC radar key such as "asr11".
%   "asr11@31" is that antenna with a 31 dBi peak (split_gain_model_rev1,
%   scale_antenna_peak_rev1); its table has its own cache file.
%   The angle range comes from the path loss output, padded by el_pad_deg
%   and snapped to el_step_deg. Gain tables are cached in cache_dir by a
%   hash of the mutual_antenna_gain commit, the type, the pattern, and the
%   grid.
%
%   Writes step2_mag_<run_id>.csv (split, with the path loss file as its
%   parent) and step2_mag_lookup_<run_id>.csv.
%
%   env: deps (pinned commits), use_pool.
%
%   Built-ins: load, save; the grid snapping uses floor and ceil.

arguments (Input)
    app
    env (1, 1) struct
    opts.pathloss_csv (1, 1) string
    opts.config_dir (1, 1) string
    opts.types (:, 1) string
    opts.models (:, 1) string
    opts.nexrad_pattern (1, 1) string
    opts.el_step_deg (1, 1) double {mustBePositive}
    opts.el_round_deg (1, 1) double {mustBePositive}
    opts.el_pad_deg (1, 1) double {mustBeNonnegative}
    opts.cache_dir (1, 1) string
    opts.out_folder (1, 1) string
end
arguments (Output)
    out_csv {mustBeText, mustBeNonempty, mustBeFile}    % the files this step wrote
end

if numel(opts.types) ~= numel(opts.models)
    error("retune:gainInputs", "Give one antenna model per radar type.");
end
[~, base] = fileparts(opts.pathloss_csv);
run_id = extractAfter(base, "step2_pathloss_");
diary(fullfile(opts.out_folder, "step2_mag_log_" + run_id + ".txt"));
cleanup = onCleanup(@() diary("off"));
fprintf("Path loss file: %s\n", opts.pathloss_csv);
parallel_flag = double(env.use_pool);

p = read_split_csv_rev1(app, opts.pathloss_csv);
cfg = load_link_budget_config_rev1(app, opts.config_dir);
mag_commit = env.deps.ref(env.deps.name == "mutual_antenna_gain");

% Pairs that need a gain: ITM and free-space pairs inside the screen.
% Dropped pairs passed the terrain check at main-beam gain and 0 dB FDR.
need = ismember(p.category, ["itm", "free_space"]) & p.within_se == 1;
q = p(need, :);
[ok, ip] = ismember(q.tx_type + "|" + q.rx_type, cfg.pairs.tx_type + "|" + cfg.pairs.rx_type);
if ~all(ok)
    error("retune:linkBudgetConfig", "A type pair has no pair inputs row.");
end
q.pct = cfg.pairs.mac_percentile_pct(ip);
[el_range_deg, el_grid_deg] = retune_gain_grid_rev1(p, opts.el_step_deg, opts.el_pad_deg);
fprintf("Gain-table range %.2f to %.2f deg over %d pairs\n", el_range_deg(1), el_range_deg(2), height(q));

% ---- Gain tables, one per radar type (cached) -----------------------------
if ~isfolder(opts.cache_dir)
    mkdir(opts.cache_dir);
end
if parallel_flag && isempty(gcp("nocreate"))
    parpool("Processes");
end
types = opts.types;
T = cell(numel(types), 1);
for k = 1:numel(types)    % a few radar types; built-ins considered: none builds a gain table
    [model, peak_dbi] = split_gain_model_rev1(opts.models(k));
    pattern = opts.nexrad_pattern;
    if ~isnan(peak_dbi)
        pattern = pattern + "|" + model + "@" + compose("%.15g", peak_dbi);    % in the hash only when set, so earlier tables stay valid
    end
    file = retune_gain_table_file_rev1(opts.cache_dir, mag_commit, types(k), pattern, el_grid_deg);
    if isfile(file)
        s = load(file, "Tk");
        T{k} = s.Tk;
        fprintf("Gain table %s: from cache\n", types(k));
        continue
    end
    tic
    if model == "nexrad"
        o = nexrad_asr11_mag_rev1(struct("seed", 1, "n_samples", 1e3, "duration_s", 60, "n_trials", 1, ...
            "atc_radar", "asr11", "nexrad_pattern", opts.nexrad_pattern));
        [scans, names] = nexrad_mode_scans_rev1();
        Tk = gain_dist_table_rev1(o.sys_nexrad.tx, scans, struct("name", types(k) + " " + opts.nexrad_pattern, ...
            "mode_names", names, "el_grid_deg", el_grid_deg, "parallel_flag", parallel_flag));
    else
        o = nexrad_asr11_mag_rev1(struct("seed", 1, "n_samples", 1e3, "duration_s", 60, "n_trials", 1, ...
            "atc_radar", model, "nexrad_pattern", opts.nexrad_pattern));
        ant = o.sys_asr11.tx;
        if ~isnan(peak_dbi)
            ant = scale_antenna_peak_rev1(ant, peak_dbi);
        end
        Tk = gain_dist_table_rev1(ant, o.sys_asr11.scan, struct("name", o.sys_asr11.name, ...
            "el_grid_deg", el_grid_deg, "parallel_flag", parallel_flag));
    end
    save(file, "Tk", "-v7.3");
    T{k} = Tk;
    fprintf("Gain table %s: built in %.0f s\n", types(k), toc);
end
tables = table(types, T, VariableNames=["type", "T"]);

% ---- One call per type pair -----------------------------------------------
[q.mag_dbi, lookup, info] = mag_type_pairs_rev1(app, q, tables, el_range_deg=el_range_deg, ...
    el_round_deg=opts.el_round_deg, parallel_flag=parallel_flag);
fprintf("Mutual antenna gain: %d pairs, %d unique angle pairs, %d groups\n", height(q), height(lookup), height(info));

saved = removevars(q, intersect(["same_site", "n0_nunits", "se_model", "se_loss_db"], string(q.Properties.VariableNames)));
out_csv = fullfile(opts.out_folder, "step2_mag_" + run_id + ".csv");
write_split_csv_rev1(app, saved, out_csv, groups=step2_split_groups_rev1(app, "mag", string(saved.Properties.VariableNames)), ...
    parent_file=opts.pathloss_csv, parent_keys=["tx", "rx"]);
write_table_atomic_rev1(lookup, fullfile(opts.out_folder, "step2_mag_lookup_" + run_id + ".csv"));
fprintf("Gain at the pair percentile: median %.1f dBi, max %.1f dBi\n", median(q.mag_dbi), max(q.mag_dbi));
end
