function summary_csv = retune_step2_cases_rev1(app, env, opts)
%retune_step2_cases_rev1  Step 2 for every link budget case from one terrain run.
%
%   summary_csv = retune_step2_cases_rev1(app, env, radar_csv=...,
%   config_dir=..., cases_csv=..., states=..., dropped_margin_db=...,
%   cache_dir=..., mag_cache_dir=..., out_folder=..., run_id=..., gain and
%   sync settings, separation_ceiling_mhz=..., in_kind=..., notes=...)
%   reads the cases (read_link_budget_cases_rev1: I/N, mutual antenna gain
%   percentile for NEXRAD-end pairs, ITM reliability) and:
%
%     1. runs the path loss stage once (retune_step2_pathloss_rev1 with
%        screen_cases): the union of every case's screen, and ITM with
%        every reliability as one array, so each terrain profile is read
%        once (cases/step2_pathloss_<run_id>_cases...);
%     2. for each case, in cases/<case_id>/: writes the configuration with
%        the case's values (write_case_config_rev1), the pair table with the
%        case's path loss column as pathloss_db, screen misses promoted
%        again with that column (case_pathloss_table_rev1), and the case's
%        screen hash
%        (the union covers the case's own screen), and runs the existing
%        gain, synchronized-gain, and link budget stages on it, so every
%        case goes through the same code as a normal run.
%
%   A pair inside the union but outside a case's own screen is evaluated
%   with its terrain path loss rather than dropped; the screen is a bound,
%   so such a pair adds a row only where terrain loss falls short of the
%   required path loss. The screen columns (rpl_db, se_limit_km) are the
%   union's, so a case with a smaller screen matches a separate run in its
%   required separations, not row for row in the evaluated pairs file (red
%   team RT-03).
%
%   Before the cases run, folders in cases/ that no current case owns
%   are named in a retune:staleCaseFolder warning (they aren't read or
%   listed). Stage 2g reads terrain itself rather than reusing stage 2a's
%   ITM values, since its reliability array differs; the stage record
%   covers cases_summary.csv only, so a rerun repeats every case (red team
%   RT-09).
%
%   pathloss_csv: stage 2a's pair table when 2a ran the union screen with
%   every reliability (the merged stage); then this stage reads it and
%   runs no terrain. Empty (default): its own path loss run, as before.
%   case_ids: run only these cases (default: every case of the sheet).
%
%   Writes cases/cases_summary.csv: case_id, the case values, and the path
%   of each case's link budget file. Returns that file.
%
%   env: as the path loss stage (ext_root, deps, use_pool, allowed_root,
%   code_commit).
%
%   Built-ins: readtable, writetable; the stages do the work.
arguments (Input)
    app
    env (1, 1) struct
    opts.radar_csv (1, 1) string
    opts.config_dir (1, 1) string
    opts.cases_csv (1, 1) string
    opts.states (1, :) string
    opts.dropped_margin_db (1, 1) double
    opts.cache_dir (1, 1) string
    opts.mag_cache_dir (1, 1) string
    opts.out_folder (1, 1) string
    opts.run_id (1, 1) string
    opts.gain_types (:, 1) string
    opts.gain_models (:, 1) string
    opts.nexrad_pattern (1, 1) string
    opts.el_step_deg (1, 1) double
    opts.el_round_deg (1, 1) double
    opts.el_pad_deg (1, 1) double
    opts.sync_types (:, 1) string
    opts.sync_off_axis_deg (1, 2) double
    opts.sync_variant (1, 1) string
    opts.sync_check_type (1, 1) string
    opts.sync_check_dbi (1, 1) double
    opts.separation_ceiling_mhz (1, 1) double
    opts.in_kind (1, 1) string
    opts.notes (1, 1) string
    opts.pathloss_csv (1, 1) string = ""
    opts.case_ids (:, 1) string = string(missing)
end
arguments (Output)
    summary_csv {mustBeText, mustBeNonempty, mustBeFile}    % the files this step wrote
end
cfg = load_link_budget_config_rev1(app, opts.config_dir);
floor_db = -Inf;
if isfield(cfg.settings, "in_floor_db"), floor_db = cfg.settings.in_floor_db; end
cases = read_link_budget_cases_rev1(app, opts.cases_csv, floor_db);
if ~(isscalar(opts.case_ids) && ismissing(opts.case_ids))
    bad = setdiff(opts.case_ids, cases.case_id);
    if ~isempty(bad)
        error("retune:linkBudgetCases", "case_ids not in %s: %s", opts.cases_csv, strjoin(bad, ", "));
    end
    cases = cases(ismember(cases.case_id, opts.case_ids), :);
end
dc = fullfile(opts.out_folder, "cases");
if ~isfolder(dc), mkdir(dc); end

% ---- 1. One path loss table for every case ----------------------------------
sfx_states = "";
if ~isempty(opts.states)
    sfx_states = "_partial_" + retune_states_tag_rev1(opts.states);
end
if opts.pathloss_csv ~= ""
    % Merged stage (Nick, December 17, 2026, 23:07): stage 2a already ran
    % the union screen with every reliability; no second terrain run.
    pl_all = read_split_csv_rev1(app, opts.pathloss_csv);
    fprintf("Cases use the stage 2a path loss table (%d pairs): %s\n", height(pl_all), opts.pathloss_csv);
else
    retune_step2_pathloss_rev1(app, env, radar_csv=opts.radar_csv, config_dir=opts.config_dir, states=opts.states, ...
        dropped_margin_db=opts.dropped_margin_db, cache_dir=opts.cache_dir, out_folder=dc, run_id=opts.run_id + "_cases", ...
        screen_cases=cases(:, ["in_db", "itm_reliability_pct"]));
    pl_all = read_split_csv_rev1(app, fullfile(dc, "step2_pathloss_" + opts.run_id + "_cases" + sfx_states + ".csv"));
end

% Radar table as the stages read it, for each case's screen hash.
radars = read_radar_table_rev1(app, opts.radar_csv);
if ~isempty(opts.states)
    radars = radars(ismember(radars.state, opts.states), :);
end
grid = struct(nexrad_pattern=opts.nexrad_pattern, el_step_deg=opts.el_step_deg, el_round_deg=opts.el_round_deg, ...
    el_pad_deg=opts.el_pad_deg);
cap = "";
if isfinite(opts.separation_ceiling_mhz), cap = "_cap" + opts.separation_ceiling_mhz; end

base_hash = screen_hash_rev1(radars, cfg, env.deps);    % what the path loss stage stamped
stale = stale_case_folders_rev1(dc, cases.case_id);   % with case_ids, unrun cases' folders show here too
if ~isempty(stale)
    warning("retune:staleCaseFolder", "Case folders from removed cases (not read, not in cases_summary.csv): %s", strjoin(stale, ", "));
end

% ---- 2. Each case through the gain and link budget stages -------------------------
lb_files = strings(height(cases), 1);
for k = 1:height(cases)
    c = cases(k, :);
    dk = fullfile(dc, c.case_id);
    cfg_dir = fullfile(dk, "config");
    write_case_config_rev1(app, opts.config_dir, cfg_dir, c);
    cfg_k = load_link_budget_config_rev1(app, cfg_dir);
    run_k = opts.run_id + "_case_" + c.case_id + sfx_states;
    % The case's path loss column, with screen misses promoted again on it
    % (red team RT-01).
    t = case_pathloss_table_rev1(app, pl_all, c.itm_reliability_pct);
    t = stamp_case_screen_hash_rev1(app, t, base_hash, screen_hash_rev1(radars, cfg_k, env.deps));   % red team RT-06
    pl_k = fullfile(dk, "step2_pathloss_" + run_k + ".csv");
    write_split_csv_rev1(app, t, pl_k, groups=step2_split_groups_rev1(app, "pathloss", string(t.Properties.VariableNames)));
    call_kw(@retune_step2_gain_rev1, app, env, merge(struct(pathloss_csv=pl_k, config_dir=cfg_dir, types=opts.gain_types, ...
        models=opts.gain_models, cache_dir=opts.mag_cache_dir, out_folder=dk), grid));
    call_kw(@retune_step2_sync_gain_rev1, app, env, merge(struct(run_id=run_k, out_folder=dk, cache_dir=opts.mag_cache_dir, ...
        sync_types=opts.sync_types, off_axis_deg=opts.sync_off_axis_deg, variant=opts.sync_variant, ...
        check_type=opts.sync_check_type, check_dbi=opts.sync_check_dbi), grid));
    retune_step2_link_budget_rev1(app, env, radar_csv=opts.radar_csv, config_dir=cfg_dir, out_folder=dk, run_id=run_k, ...
        states=opts.states, mag_variant=opts.sync_variant, in_db_override=NaN, ...
        separation_ceiling_mhz=opts.separation_ceiling_mhz, in_kind=opts.in_kind, notes=opts.notes + " Case " + c.case_id + ".");
    lb_files(k) = fullfile(dk, "link_budget_" + run_k + "_" + opts.sync_variant + cap + ".csv");
    if ~isfile(lb_files(k))
        error("retune:linkBudgetCases", "Case %s: link budget file not written: %s", c.case_id, lb_files(k));
    end
    fprintf("Case %s done: %s\n", c.case_id, lb_files(k));
end
summary = [cases, table(lb_files, VariableNames="link_budget_csv")];
summary_csv = fullfile(dc, "cases_summary.csv");
writetable(summary, summary_csv);
end

function s = merge(a, b)
s = a;
for f = string(fieldnames(b))'
    s.(f) = b.(f);
end
end

function call_kw(fn, app, env, s)
% Name-value call from a struct, as the pipeline's stage calls do.
args = namedargs2cell(s);
fn(app, env, args{:});
end
