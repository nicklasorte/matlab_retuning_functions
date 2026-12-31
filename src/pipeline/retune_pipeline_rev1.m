function out = retune_pipeline_rev1(app, opts)
%retune_pipeline_rev1  The whole retuning pipeline, from a GMF Excel file and an inputs workbook to frequency plans.
%
%   out = retune_pipeline_rev1(app, gmf_xlsx=..., inputs_xlsx=..., rev=...)
%   runs every step. run_retune_rev1.m at the repo root is the simple way
%   to call it.
%
%     0. Setup: downloads the dependency repos at their pinned commits
%        (deps_csv; retune_setup_rev1) into work_root/external. In the
%        compiled app (isdeployed), the code is built in and nothing is
%        downloaded; the commits come from retune_build_info_rev1.
%     1. Cleans the GMF records (retune_step1_clean_gmf_rev1).
%     2. Link budget: pair screen and path loss
%        (retune_step2_pathloss_rev1), mutual antenna gain
%        (retune_step2_gain_rev1), worst-case gain for radars that rotate
%        in step (retune_step2_sync_gain_rev1), and the link budget with
%        the separation ceiling (retune_step2_link_budget_rev1). A second
%        link budget at optional_in_db finds the pairs that get the
%        optional separation. With an inputs sheet link_budget_cases,
%        stage 2g evaluates the cases (I/N, mutual antenna gain
%        percentile, ITM reliability) that pipeline setting run_cases
%        picks (all, needed by the scenarios and the margin, or none)
%        from stage 2a's terrain run: 2a screens the union of those cases
%        and runs ITM with every reliability of the sheet, so 2g reads no
%        terrain (retune_step2_cases_rev1; step2/cases/<case_id>/).
%     2s. With pipeline setting run_scenarios = true, every row of the
%        inputs sheet scenarios is solved with CP-SAT after the link budget
%        (retune_scenarios_rev1; step3/scenarios/<scenario>/ and
%        step3/scenarios/scenarios_summary.csv), on the baseline link
%        budget or a stage 2g case. This runs even with stop_after_step = 2.
%     3. Plans: step1_phase then step2_phase, solved together
%        (retune_step3_staged_rev1; exact search, GA fallback). If radars
%        stay stuck, the blockers that would free them
%        (retune_step3_unblock_rev1, blocker_radar_types only) join step 1
%        in the step-1 band, and the plan is solved again, up to
%        max_blocker_rounds times.
%     3i. I/N of the final plan at its own frequencies, against the
%        criterion and today (retune_plan_interference_rev1): the pairs a
%        ceiling or a cap at today's separation leaves above the criterion.
%        A line in the summary and plan_interference_*.csv beside the plan.
%
%   Both Excel files are inputs. The inputs workbook has one sheet per
%   input: radar_systems, tx_emission_masks, rx_selectivity, pair_inputs,
%   run_settings, gmf_equipment_map (link budget configuration),
%   ga_settings (phases and bands), pipeline_settings
%   (retune_pipeline_settings_rev1 lists every row), gmf_exclusions, and
%   gmf_shared_locations (GMF review lists); an optional
%   gmf_height_overrides sheet replaces listed GMF antenna heights in
%   step 1. The sheets are unpacked, as
%   text, into work_root/data/rev<rev>/inputs.
%
%   Outputs go to work_root/data/rev<rev>/ (step1, step2, step3). Each
%   stage records a hash of its inputs (input files, settings, pinned
%   commits, and the step code) in stage_<name>.csv and is skipped on a
%   rerun when nothing changed. Path loss and gain tables are also cached
%   across revs (work_root/data/link_budget/cache), so a new GMF file only
%   computes the paths that are new.
%
%   Name-value options:
%     gmf_xlsx     GMF Excel file (required)
%     inputs_xlsx  inputs workbook (required)
%     limits_xlsx  per-record forbidden channels as their own Excel file,
%                  sheet channel_limits (record_id, forbid_lo_mhz,
%                  forbid_hi_mhz; other columns such as name, latitude and
%                  longitude are kept), for example the maritime NEXRAD
%                  limits; "" for none (default). Used like a channel_limits
%                  sheet of the inputs workbook; giving both stops the run.
%     rev          revision number for the output folder (required)
%     states       two-letter states, or "all" (required); output names use
%                  retune_states_tag_rev1 ("lower48" for the 48 contiguous
%                  states and DC)
%     work_root    folder for outputs, caches, and dependency repos
%                  (default: the current folder)
%     deps_csv     dependency pins (default: this repo's
%                  config/pipeline_dependencies_rev1.csv)
%     use_pool     parallel pool for path loss and gain (true)
%     rev_dir      output folder (default: work_root/data/rev<rev>); must
%                  be work_root or inside it
%     cache_dir    path loss and gain caches (default:
%                  work_root/data/link_budget/cache)
%     code_folder  where the dependency repos are downloaded (default:
%                  work_root/external)
%     force        rerun every stage (false)
%     tf_itm_dll   path loss from SEADLib's ITM DLL with the USGS terrain in
%                  seadlib_dir, Windows only, with smooth-earth takeoff
%                  angles; false for matlab_itm (retune_itm_engine_rev1)
%     seadlib_dir  folder with SEADLib.dll and the USGS terrain ("C:\USGS")
%
%   out: rev_dir, clean_csv, maritime_compare_csv (step 1 records against
%   the channel_limits sheet; "" without that sheet), link_budget_csv, plan_step1_csv,
%   plan_step2_csv, kept_csv, blockers (added to step 1), interference_csv, summary,
%   histogram_png (retune_run_histogram_rev1, or plot_plan_histogram_rev1
%   with the exact engine; beside the plan).
%
%   Built-ins: the work is in the step functions and the functions they call.

arguments
    app
    opts.gmf_xlsx (1, 1) string
    opts.inputs_xlsx (1, 1) string
    opts.limits_xlsx (1, 1) string = ""
    opts.rev (1, 1) double {mustBeInteger, mustBePositive}
    opts.states (1, :) string
    opts.work_root (1, 1) string = string(pwd)
    opts.deps_csv (1, 1) string = ""
    opts.use_pool (1, 1) logical = true
    opts.rev_dir (1, 1) string = ""
    opts.cache_dir (1, 1) string = ""
    opts.code_folder (1, 1) string = ""
    opts.force (1, 1) logical = false
    opts.tf_itm_dll (1, 1) logical = false
    opts.seadlib_dir (1, 1) string = "C:\USGS"
end

t_total = tic;
engine = retune_itm_engine_rev1([], opts.tf_itm_dll, opts.seadlib_dir);   % a DLL run off Windows stops here
if engine.tf_itm_dll
    retune_say_rev1(app, "Path loss engine: SEADLib ITM DLL, USGS terrain in " + engine.seadlib_dir + ", smooth-earth takeoff angles");
end
deployed = isdeployed;
work = string(abs_folder(opts.work_root));
opts.gmf_xlsx = find_input(opts.gmf_xlsx, work, "GMF file");
opts.inputs_xlsx = find_input(opts.inputs_xlsx, work, "Inputs workbook");
here = pwd;
back = onCleanup(@() cd(here));
cd(work);                                         % stage records are relative to the work folder
ext_root = fullfile(work, "external");
if opts.code_folder ~= ""
    ext_root = string(abs_folder(opts.code_folder));
end
if deployed
    % Compiled app: every code repo is built in; the commits come from the
    % build (retune_build_info_rev1, written by build_retune_app_rev1).
    [deps, code_commit] = retune_build_info_rev1();
    code_root = "";
    pins = strings(0, 1);
    retune_say_rev1(app, "Compiled app: pipeline code " + extractBefore(code_commit + "       ", 8));
else
    code_root = string(fileparts(fileparts(fileparts(mfilename("fullpath")))));
    if opts.deps_csv == ""
        opts.deps_csv = fullfile(code_root, "config", "pipeline_dependencies_rev1.csv");
    end
    opts.deps_csv = find_input(opts.deps_csv, work, "Dependency list");
    addpath(fullfile(code_root, "src", "pipeline"), fullfile(code_root, "src", "optimize"));
    retune_say_rev1(app, "Setup: checking the pinned code repos (downloads only missing or old ones)");
    t_setup = tic;
    deps = retune_setup_rev1([], ext_root, opts.deps_csv);
    retune_say_rev1(app, "Setup: done in " + took(toc(t_setup)));
    code_commit = git_head_commit_rev1(code_root);
    pins = opts.deps_csv;
end
env = struct(work_root=work, ext_root=ext_root, deps=deps, use_pool=opts.use_pool, code_commit=code_commit, ...
    deployed=deployed, allowed_root="");

tag = "rev" + opts.rev;
rev_dir = fullfile(work, "data", tag);
if opts.rev_dir ~= ""
    rev_dir = string(abs_folder(opts.rev_dir));
    if rev_dir ~= work && ~startsWith(rev_dir, work + filesep)
        error("retune:pipeline", "rev_dir must be work_root or inside it (%s): %s", work, rev_dir);
    end
end
env.allowed_root = rev_dir;                           % outputs with GMF data stay in the rev folder
d1 = fullfile(rev_dir, "step1");
d2 = fullfile(rev_dir, "step2");
d3 = fullfile(rev_dir, "step3");
for f = [d1, d2, d3]
    if ~isfolder(f)
        mkdir(f);
    end
end

% Inputs workbook: one sheet per input, unpacked as text; the stages hash these files.
t_in = tic;
d0 = fullfile(rev_dir, "inputs");
lb_cfg = ["radar_systems"; "tx_emission_masks"; "rx_selectivity"; "pair_inputs"; "run_settings"; "gmf_equipment_map"];
unpack_workbook_rev1([], opts.inputs_xlsx, fullfile(d0, "link_budget_config"), lb_cfg, lb_cfg + "_rev1.csv");
other = ["ga_settings"; "pipeline_settings"; "gmf_exclusions"; "gmf_shared_locations"];
unpack_workbook_rev1([], opts.inputs_xlsx, d0, other, other + "_rev1.csv");
% Optional sheet: link budget cases (I/N, mutual antenna gain percentile,
% ITM reliability), all from one step 2 run (stage 2g).
cases_csv = "";
if ismember("link_budget_cases", sheetnames(opts.inputs_xlsx))
    unpack_workbook_rev1([], opts.inputs_xlsx, d0, "link_budget_cases", "link_budget_cases_rev1.csv");
    cases_csv = fullfile(d0, "link_budget_cases_rev1.csv");
end
% Optional sheet: GMF antenna heights to replace (step 1).
heights_csv = "";
if ismember("gmf_height_overrides", sheetnames(opts.inputs_xlsx))
    unpack_workbook_rev1([], opts.inputs_xlsx, d0, "gmf_height_overrides", "gmf_height_overrides_rev1.csv");
    heights_csv = fullfile(d0, "gmf_height_overrides_rev1.csv");
end
% Optional sheet: scenarios (pipeline setting run_scenarios = true).
scen_csv = "";
if ismember("scenarios", sheetnames(opts.inputs_xlsx))
    unpack_workbook_rev1([], opts.inputs_xlsx, d0, "scenarios", "scenarios_rev1.csv");
    scen_csv = fullfile(d0, "scenarios_rev1.csv");
end
% Optional sheet: CP-SAT step 3 settings (pipeline setting step3_engine = cpsat).
cpsat_csv = "";
if ismember("cpsat_settings", sheetnames(opts.inputs_xlsx))
    unpack_workbook_rev1([], opts.inputs_xlsx, d0, "cpsat_settings", "cpsat_settings_rev1.csv");
    cpsat_csv = fullfile(d0, "cpsat_settings_rev1.csv");
end
% Optional sheet: per-record forbidden channels (cpsat setting
% channel_limits = on; maritime NEXRAD limits, Nick, December 19, 2026).
% They come from the inputs workbook's channel_limits sheet or from their
% own Excel file (limits_xlsx, the maritime NEXRAD run's output; Nick,
% December 19, 2026), not both.
limits_csv = "";
limits_src = opts.inputs_xlsx;
if opts.limits_xlsx ~= ""
    if ~isfile(opts.limits_xlsx)
        error("retune:inputsWorkbook", "limits_xlsx %s not found.", opts.limits_xlsx);
    end
    if ismember("channel_limits", sheetnames(opts.inputs_xlsx))
        error("retune:inputsWorkbook", "Channel limits are in both the inputs workbook (sheet channel_limits) and limits_xlsx %s; give one.", opts.limits_xlsx);
    end
    if ~ismember("channel_limits", sheetnames(opts.limits_xlsx))
        error("retune:inputsWorkbook", "limits_xlsx %s has no channel_limits sheet.", opts.limits_xlsx);
    end
    limits_src = opts.limits_xlsx;
end
if ismember("channel_limits", sheetnames(limits_src))
    unpack_workbook_rev1([], limits_src, d0, "channel_limits", "channel_limits_rev1.csv");
    limits_csv = fullfile(d0, "channel_limits_rev1.csv");
end
cfg_dir = fullfile(d0, "link_budget_config");
cfg_files = fullfile(cfg_dir, lb_cfg + "_rev1.csv");
emis_csv = fullfile(cfg_dir, "tx_emission_masks_rev1.csv");    % step 3 reads the ATC edges from it
ga_settings = fullfile(d0, "ga_settings_rev1.csv");
ps_file = fullfile(d0, "pipeline_settings_rev1.csv");
lists = fullfile(d0, ["gmf_exclusions_rev1.csv"; "gmf_shared_locations_rev1.csv"]);
ps = retune_pipeline_settings_rev1([], ps_file);
if ps.step3_engine == "cpsat"
    if cpsat_csv == ""
        error("retune:inputsWorkbook", "step3_engine is cpsat but the inputs workbook %s has no cpsat_settings sheet.", opts.inputs_xlsx);
    end
    cps = read_cpsat_settings_rev1([], cpsat_csv);    % stop now on a bad sheet, not after step 2
    if cps.margin_mhz > 0 && ~ismember(cps.margin_case, case_ids(cases_csv))
        error("retune:inputsWorkbook", "margin_case %s isn't a case_id of the link_budget_cases sheet.", cps.margin_case);
    end
end
if ps.run_scenarios
    if scen_csv == "" || ps.step3_engine ~= "cpsat"
        error("retune:inputsWorkbook", "run_scenarios needs step3_engine = cpsat and a scenarios sheet.");
    end
    % Every scenario's settings and cases, now: stage 2s reads them after
    % path loss.
    [ids_s, purpose_s] = case_ids(cases_csv);
    scen_margins = check_scenarios_rev1([], read_ga_settings_like(scen_csv), read_ga_settings_like(cpsat_csv), ids_s, purpose_s, limits_csv ~= "");
end
if ~isempty(ps.sep_distance_tx) && ps.sep_distance_margin_mhz > 0
    if ps.step3_engine ~= "cpsat" || ~ismember(cps.margin_case, case_ids(cases_csv))
        error("retune:inputsWorkbook", "sep_distance_margin_mhz needs step3_engine = cpsat and a cpsat margin_case that link_budget_cases lists.");
    end
end
if ~isempty(ps.workbook_plans)     % stop now, not after the plan
    if cpsat_csv == ""
        error("retune:inputsWorkbook", "workbook_plans needs step3_engine = cpsat and a cpsat_settings sheet.");
    end
    [Tsc, Tca] = deal(table());
    if scen_csv ~= "", Tsc = read_ga_settings_like(scen_csv); end
    if cases_csv ~= "", Tca = read_ga_settings_like(cases_csv); end
    check_workbook_settings_rev1([], ps, read_ga_settings_like(cpsat_csv), Tsc, Tca, cfg_dir);
end
% Step 3 hashes the settings without the workbook_* rows, which only step 4
% reads: a new page header doesn't solve again and replace a finished plan.
Tps = read_ga_settings_like(ps_file);
ps_step3 = fullfile(d0, "pipeline_settings_step3_rev1.csv");
writetable(Tps(~startsWith(strtrim(Tps.setting), "workbook_"), :), ps_step3);
% Link budget cases this run computes (Nick, December 17, 2026, 23:07: run
% them only when asked; stage 2a and 2g share one terrain run).
need_ids = strings(0, 1);
cases_tbl = table();
all_rels = zeros(1, 0);
if cases_csv ~= ""
    all_ids = case_ids(cases_csv);
    lb_named = strings(0, 1);
    if ps.run_scenarios
        Tsc = read_ga_settings_like(scen_csv);
        if ismember("lb_case", string(Tsc.Properties.VariableNames))
            lb_named = fillmissing(Tsc.lb_case, "constant", "");
        end
    end
    if ps.run_scenarios
        lb_named = [lb_named; scen_margins];
    end
    if ps.step3_engine == "cpsat" && (cps.margin_mhz > 0 || (~isempty(ps.sep_distance_tx) && ps.sep_distance_margin_mhz > 0))
        lb_named = [lb_named; cps.margin_case];      % the baseline's margin, or stage 2h's margin pairs
    end
    need_ids = needed_case_ids_rev1([], ps.run_cases, all_ids, lb_named, "");
    Tcases = read_ga_settings_like(cases_csv);
    all_rels = unique(str2double(Tcases.itm_reliability_pct))';
    if ~isempty(need_ids)
        cases_tbl = Tcases(ismember(strtrim(Tcases.case_id), need_ids), :);
        cases_tbl = table(str2double(cases_tbl.in_db), str2double(cases_tbl.itm_reliability_pct), ...
            VariableNames=["in_db", "itm_reliability_pct"]);
    end
end
% Check the step 3 settings now, so an inputs workbook older than this code
% stops the run here, not after hours of path loss.
missing = ga_settings_missing_rev1(read_ga_settings_rev1([], ga_settings), [ps.step1_phase, ps.step2_phase]);
if ~isempty(missing)
    error("retune:inputsWorkbook", "The inputs workbook %s is older than this code: its ga_settings sheet lacks %s. " + ...
        "Use the newest inputs workbook, or add those rows, and run again; finished stages are reused.", ...
        opts.inputs_xlsx, strjoin(missing, ", "));
end
retune_say_rev1(app, "Inputs: workbook unpacked and settings read in " + took(toc(t_in)));

rel = @(p) replace(erase(string(p), work + filesep), "\", "/");   % same text on Windows, Mac, and Linux
variant = ps.sync_variant;
% Step code in each stage hash: the files when running from source; in the
% compiled app, the build's commits stand in for them (in_hash).
code = @(name) code_file(deployed, code_root, name);
in_hash = @(work_, files, settings) stage_inputs_hash(work_, files, settings, deployed, deps, code_commit, code_root);
cache = fullfile(work, "data", "link_budget", "cache");
if opts.cache_dir ~= ""
    cache = string(abs_folder(opts.cache_dir));
end

% ---- 1. Clean GMF ----------------------------------------------------------
clean = fullfile(d1, "clean_gmf_" + tag + ".csv");
v1 = struct(gmf_xlsx=opts.gmf_xlsx, equip_map=fullfile(cfg_dir, "gmf_equipment_map_rev1.csv"), out_folder=d1, ...
    run_id=tag, exclusion_csv=lists(1), shared_csv=lists(2));
if ~isempty(ps.replace_from)
    % Replacement scenario: in the hash only when set, so earlier runs
    % keep theirs.
    v1.replace_from = ps.replace_from;
    v1.replace_to = ps.replace_to;
end
step1_files = [opts.gmf_xlsx; lists; pins; cfg_files; code("retune_step1_clean_gmf_rev1"); code("relabel_radar_types_rev1")];
if heights_csv ~= ""
    % Height overrides: in the hash only when the sheet is there, so earlier
    % runs keep theirs.
    v1.height_override_csv = heights_csv;
    step1_files = [step1_files; heights_csv];
end
% Step 1 rules from the settings: in the hash only when set (same reason).
if isfinite(ps.max_ant_height_m)
    v1.max_ant_height_m = ps.max_ant_height_m;
end
if ps.merge_half_mhz_pairs
    v1.merge_half_mhz_pairs = true;
end
if ps.near_agency_km > 0
    v1.near_agency_km = ps.near_agency_km;
end
if ps.near_all_agencies
    v1.near_all_agencies = true;
end
if ps.merge_pair_mhz > 0
    v1.merge_pair_mhz = ps.merge_pair_mhz;
    v1.merge_pair_types = ps.merge_pair_types;
end
h = in_hash(work, step1_files, v1);
stage(app, work, "1_clean_gmf", h, d1, opts.force, @() call(@retune_step1_clean_gmf_rev1, app, env, v1), clean);

% Maritime NEXRAD limits against today's GMF frequencies (Nick, December
% 19, 2026: "compare the calculate frequency cutoff with the current
% nexrad frequencies"). Cheap, so no stage cache. Band: the CP-SAT NEXRAD
% band (nc_nexrad_band_mhz in the NEXRAD-clear baseline).
maritime_csv = "";
if limits_csv ~= "" && ps.step3_engine == "cpsat"
    if isfield(cps, "nc_nexrad_band_mhz")
        cmp_band = cps.nc_nexrad_band_mhz;
    else
        cmp_band = cps.nexrad_band_mhz;
    end
    maritime_csv = fullfile(d1, "maritime_compare_" + tag + ".csv");
    retune_maritime_compare_rev1(app, clean, limits_csv, maritime_csv, band_mhz=cmp_band);
end

% States: a list, or every state in the clean records.
states = opts.states;
if isscalar(states) && lower(states) == "all"
    c = readtable(clean, TextType="string", Delimiter=",");
    states = unique(c.state)';
    run2 = tag;
    pieces_states = strings(1, 0);
    states_tag = "all";
else
    states_tag = retune_states_tag_rev1(states);         % "lower48", or the joined codes
    run2 = tag + "_partial_" + states_tag;
    pieces_states = states;
end
if ~isempty(ps.workbook_plans)     % stop now, before path loss, if a record has no group name
    Tg = readtable(clean, TextType="string", Delimiter=",");
    workbook_group_names_rev1([], Tg(ismember(Tg.state, states), :), ps.workbook_groups);
end

% ---- 2. Link budget ------------------------------------------------------------
pl = fullfile(d2, "step2_pathloss_" + run2 + ".csv");
v = struct(radar_csv=clean, config_dir=cfg_dir, states=pieces_states, dropped_margin_db=ps.dropped_margin_db, ...
    cache_dir=fullfile(cache, "pieces"), out_folder=d2, run_id=tag);
if engine.tf_itm_dll
    v.tf_itm_dll = true;                 % in the hash only when on, so matlab_itm runs keep their hash
end
if ~isempty(cases_tbl) && ~engine.tf_itm_dll
    % Merged stage, only when this run computes a case: every reliability
    % of the cases sheet for every path (one cache key whichever cases
    % run) and the union screen of those cases. With no case to run, 2a
    % stays the baseline screen at one reliability and keeps its cache.
    v.extra_reliabilities = all_rels;
    v.screen_cases = cases_tbl;
end
h = in_hash(work, [clean; cfg_files; pins; code("retune_step2_pathloss_rev1")], v);
if engine.tf_itm_dll
    v.seadlib_dir = engine.seadlib_dir;  % where the DLL and terrain are, like cache_dir, isn't hashed
end
% Stage workbook: only the ITM path loss, takeoff angles, and ids, the
% least data another run needs to skip the terrain work (Nick, December 15,
% 2026). The other stages are cheap to recompute and keep no workbook.
itm_file = fullfile(d2, "step2_itm_pathloss_" + run2 + ".csv");
stage(app, work, "2a_pathloss", h, d2, opts.force, @() call(@retune_step2_pathloss_rev1, app, env, v), pl, ...
    rel(itm_file), @(f) call(@retune_step2_pathloss_rev1, app, env, merge(v, struct(pathloss_lookup=f(1)))));

grid = struct(nexrad_pattern=ps.nexrad_pattern, el_step_deg=ps.gain_el_step_deg, el_round_deg=ps.gain_el_round_deg, ...
    el_pad_deg=ps.gain_el_pad_deg);
mg = fullfile(d2, "step2_mag_" + run2 + ".csv");
v = merge(struct(pathloss_csv=pl, config_dir=cfg_dir, types=ps.gain_types, models=ps.gain_models, ...
    cache_dir=fullfile(cache, "mag"), out_folder=d2), grid);
h = in_hash(work, [split_files(pl, variant); cfg_files; pins; code("retune_step2_gain_rev1"); code("split_gain_model_rev1"); code("scale_antenna_peak_rev1"); code("retune_gain_grid_rev1")], v);
stage(app, work, "2b_gain", h, d2, opts.force, @() call(@retune_step2_gain_rev1, app, env, v), mg);

ms = fullfile(d2, "step2_mag_" + run2 + "_" + variant + ".csv");
v = merge(struct(run_id=run2, out_folder=d2, cache_dir=fullfile(cache, "mag"), sync_types=ps.sync_radar_types, ...
    off_axis_deg=ps.sync_off_axis_deg, variant=variant, check_type=ps.sync_check_type, check_dbi=ps.sync_check_dbi), grid);
h = in_hash(work, [split_files(pl, variant); split_files(mg, variant); pins; code("retune_step2_sync_gain_rev1"); code("retune_gain_grid_rev1")], v);
stage(app, work, "2c_sync_gain", h, d2, opts.force, @() call(@retune_step2_sync_gain_rev1, app, env, v), ms);

cap = "";
if isfinite(ps.separation_ceiling_mhz)
    cap = "_cap" + ps.separation_ceiling_mhz;
end
lb = fullfile(d2, "link_budget_" + run2 + "_" + variant + cap + ".csv");
v = struct(radar_csv=clean, config_dir=cfg_dir, out_folder=d2, run_id=run2, states=pieces_states, mag_variant=variant, ...
    in_db_override=NaN, separation_ceiling_mhz=ps.separation_ceiling_mhz, in_kind=ps.lb_in_kind, notes=ps.lb_notes);
lb_inputs = [clean; split_files(pl, variant); split_files(ms, variant); cfg_files; pins; code("retune_step2_link_budget_rev1")];
h = in_hash(work, lb_inputs, v);
stage(app, work, "2d_link_budget", h, d2, opts.force, @() call(@retune_step2_link_budget_rev1, app, env, v), lb);

soft = "";
if isfinite(ps.optional_in_db)
    sfx = "_in" + replace(string(ps.optional_in_db), "-", "m");
    soft = fullfile(d2, "link_budget_" + run2 + "_" + variant + cap + sfx + "_evaluated.csv");
    v.in_db_override = ps.optional_in_db;
    h = in_hash(work, lb_inputs, v);
    stage(app, work, "2e_link_budget_optional", h, d2, opts.force, @() call(@retune_step2_link_budget_rev1, app, env, v), soft);
end

% Step 2f: the link budget at today's frequencies (optional setting
% baseline_bands_mhz). Reads the 2d evaluated list; no propagation.
if ps.baseline_bands ~= ""
    ev = replace(lb, ".csv", "_evaluated.csv");
    vb = struct(eval_csv=ev, radar_csv=clean, out_folder=d2, run_id=run2, bands=ps.baseline_bands, ...
        criteria=ps.baseline_criteria, i_n_kind=ps.lb_in_kind);
    hb = in_hash(work, [ev; clean; pins; code("retune_step2_baseline_rev1")], vb);
    stage(app, work, "2f_baseline", hb, d2, opts.force, @() call(@retune_step2_baseline_rev1, app, env, vb), ...
        fullfile(d2, "baseline_victims_" + run2 + ".csv"));
end

% Step 2g: every link budget case from one terrain run (optional sheet
% link_budget_cases). Each case's link budget is in step2/cases/<case_id>/.
if ~isempty(need_ids)
    vc = merge(struct(radar_csv=clean, config_dir=cfg_dir, cases_csv=cases_csv, states=pieces_states, ...
        dropped_margin_db=ps.dropped_margin_db, cache_dir=fullfile(cache, "pieces"), mag_cache_dir=fullfile(cache, "mag"), ...
        out_folder=d2, run_id=tag, gain_types=ps.gain_types, gain_models=ps.gain_models, sync_types=ps.sync_radar_types, ...
        sync_off_axis_deg=ps.sync_off_axis_deg, sync_variant=variant, sync_check_type=ps.sync_check_type, ...
        sync_check_dbi=ps.sync_check_dbi, separation_ceiling_mhz=ps.separation_ceiling_mhz, in_kind=ps.lb_in_kind, ...
        notes=ps.lb_notes, case_ids=need_ids), grid);
    if ~engine.tf_itm_dll
        vc.pathloss_csv = pl;        % stage 2a's union table: no second terrain run
    end
    hc = in_hash(work, [clean; cfg_files; cases_csv; pl; pins; code("retune_step2_cases_rev1"); code("retune_step2_pathloss_rev1"); ...
        code("retune_step2_gain_rev1"); code("split_gain_model_rev1"); code("scale_antenna_peak_rev1"); code("retune_step2_sync_gain_rev1"); code("retune_step2_link_budget_rev1")], vc);
    stage(app, work, "2g_cases", hc, d2, opts.force, @() call(@retune_step2_cases_rev1, app, env, vc), ...
        fullfile(d2, "cases", "cases_summary.csv"));
end

% Case link budgets (stage 2g) by case_id, for scenarios and the margin.
case_files = table(strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), VariableNames=["case_id", "lb_file", "eval_file", "purpose"]);
if ~isempty(need_ids)
    [ids_c, pur_c] = case_ids(cases_csv);
    pur_c = pur_c(ismember(ids_c, need_ids));
    ids_c = ids_c(ismember(ids_c, need_ids));
    sfx_c = extractAfter(run2, strlength(tag));      % "_partial_<states>" on a state subset, as the stage names them
    lbc = fullfile(d2, "cases", ids_c, "link_budget_" + tag + "_case_" + ids_c + sfx_c + "_" + variant + cap + ".csv");
    case_files = table(ids_c, lbc, replace(lbc, ".csv", "_evaluated.csv"), pur_c, VariableNames=case_files.Properties.VariableNames);
end
margin_eval = "";
if ps.step3_engine == "cpsat" && cps.margin_mhz > 0
    margin_eval = case_files.eval_file(case_files.case_id == cps.margin_case);
end

% Step 2h: separation against distance from the calculated separations
% (setting sep_distance_pairs; Nick, December 21, 2026). Reads the 2d
% evaluated list and the step 1 records; no propagation. With
% sep_distance_margin_mhz above 0, the margin pairs of the CP-SAT margin
% case (a 2g case) count at that separation.
if ~isempty(ps.sep_distance_tx)
    ev = replace(lb, ".csv", "_evaluated.csv");
    d2h = fullfile(d2, "sep_distance");
    vd = struct(tx_family=ps.sep_distance_tx, rx_family=ps.sep_distance_rx, bin_km=ps.sep_distance_bin_km, ...
        max_km=ps.sep_distance_max_km, pct=ps.sep_distance_pct, ceiling_mhz=ps.sep_distance_ceiling_mhz, ...
        unsolvable_mhz=ps.sep_distance_unsolvable_mhz);
    hin = [ev; clean; pins; code("retune_sep_distance_rev1"); code("separation_by_distance_rev1"); ...
        code("group_prctile_rev1"); code("plot_separation_by_distance_rev1"); code("sep_distance_read_pairs_rev1"); code("plot_sep_distance_compare_rev1")];
    if ps.sep_distance_margin_mhz > 0
        if ps.step3_engine ~= "cpsat" || ~any(case_files.case_id == cps.margin_case)
            error("retune:inputsWorkbook", "sep_distance_margin_mhz needs the CP-SAT margin case (cpsat margin_case) among the stage 2g cases.");
        end
        vd.margin_eval = case_files.eval_file(case_files.case_id == cps.margin_case);
        vd.margin_mhz = ps.sep_distance_margin_mhz;
        hin = [hin; vd.margin_eval];
    end
    hd = in_hash(work, hin, vd);
    vda = namedargs2cell(vd);
    stage(app, work, "2h_sep_distance", hd, d2h, opts.force, ...
        @() retune_sep_distance_rev1(app, ev, clean, d2h, run2, vda{:}), fullfile(d2h, "sep_distance_summary_" + run2 + ".csv"));
end

% Step 2s: every scenario of the scenarios sheet (setting run_scenarios).
if ps.run_scenarios
    d3s = fullfile(d3, "scenarios");
    if ~isfolder(d3s), mkdir(d3s); end
    vs = struct(scenarios_file=scen_csv, cpsat_file=cpsat_csv, lb_file=lb, case_files=case_files, ...
        margin_eval_file=margin_eval, gmf_file=clean, states=states, settings_file=ga_settings, ...
        step1_phase=ps.step1_phase, step2_phase=ps.step2_phase, out_root=d3s, lb_label=rel(lb), limits_file=limits_csv, ...
        config_dir=cfg_dir, histogram_split=ps.histogram_split);
    hs = in_hash(work, [lb; emis_csv; scen_csv; cpsat_csv; limits_csv(limits_csv ~= ""); clean; ga_settings; case_files.lb_file; case_files.eval_file; pins; ...
        code("retune_scenarios_rev1"); code("retune_step3_cpsat_rev1"); code("retune_run_histogram_rev1"); code("plot_plan_bands_rev1")], ...
        struct(states=states, histogram_split=ps.histogram_split));
    stage(app, work, "2s_scenarios", hs, d3s, opts.force, @() call_plain(@retune_scenarios_rev1, vs), ...
        fullfile(d3s, "scenarios_summary.csv"));
end

if ps.stop_after_step == 2
    % Setting stop_after_step = 2: the link budget (and baseline) only.
    lines = ["DRAFT//PRE-DECISIONAL"; "rev " + opts.rev + "; stopped after step 2 (setting stop_after_step); pipeline code " + ...
        extractBefore(env.code_commit + "       ", 8); "link budget: " + rel(lb)];
    writelines(lines, fullfile(rev_dir, "pipeline_summary.txt"));
    out = struct(rev_dir=rev_dir, clean_csv=clean, maritime_compare_csv=maritime_csv, link_budget_csv=lb, summary=lines);
    retune_say_rev1(app, "Stopped after step 2 (setting stop_after_step = 2)");
    return
end

% ---- 3. Plans, with blockers added in rounds ------------------------------------
settings = read_ga_settings_rev1([], ga_settings);
b_lo = str2double(settings.value(settings.setting == ps.step1_phase + "_to_lo_mhz"));    % blockers move into the step-1 band
b_hi = str2double(settings.value(settings.setting == ps.step1_phase + "_to_hi_mhz"));
if isempty(b_lo) || isempty(b_hi) || isnan(b_lo) || isnan(b_hi)
    error("retune:pipeline", "The GA settings have no band for phase %s.", ps.step1_phase);
end
h3 = in_hash(work, [lb; emis_csv; replace(lb, ".csv", "_evaluated.csv"); soft(soft ~= ""); clean; ga_settings; ps_step3; pins; ...
    cpsat_csv(cpsat_csv ~= ""); limits_csv(limits_csv ~= ""); margin_eval(margin_eval ~= ""); code("retune_step3_staged_rev1"); code("retune_step3_unblock_rev1")], ...
    struct(states=states));
m3 = fullfile(rev_dir, "stage_3_plans.csv");
if ~opts.force && stage_up_to_date_rev1([], m3, h3)
    retune_say_rev1(app, "Step 3_plans: inputs unchanged, skipped");
elseif ps.step3_engine == "cpsat"
    % One CP-SAT solve under the cpsat_settings sheet (no blocker rounds:
    % the solver moves any radar the settings let move).
    t3 = tic;
    retune_say_rev1(app, "Step 3: CP-SAT plan");
    run_dir = retune_step3_cpsat_rev1([], lb_file=lb, gmf_file=clean, states=states, settings_file=ga_settings, ...
        cpsat_file=cpsat_csv, step1_phase=ps.step1_phase, step2_phase=ps.step2_phase, out_root=d3, lb_label=rel(lb), ...
        margin_eval_file=margin_eval, baseline=true, limits_file=limits_csv, config_dir=cfg_dir);
    final = run_name(run_dir);
    outs = string(fullfile(run_dir, {dir(fullfile(run_dir, "*.csv")).name}))';
    stage_record_rev1([], m3, h3, rel(outs));
    writelines(final, fullfile(rev_dir, "final_plan_run.txt"));
    retune_say_rev1(app, "Step 3_plans: CP-SAT done in " + took(toc(t3)));
else
    t3 = tic;
    blockers = table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_id", "to_lo_mhz", "to_hi_mhz"]);
    for round_k = 1:ps.max_blocker_rounds + 1
        retune_say_rev1(app, "Step 3: plan round " + round_k + " (" + height(blockers) + " blockers added to step 1)");
        t_round = tic;
        run_dir = retune_step3_staged_rev1([], lb_file=lb, gmf_file=clean, states=states, states_tag=states_tag, settings_file=ga_settings, ...
            step1_phase=ps.step1_phase, step2_phase=ps.step2_phase, extra_step1=blockers, label="_round" + round_k, ...
            soft_eval_file=soft, soft_mhz=ps.optional_separation_mhz, out_root=d3, lb_label=rel(lb), soft_label=rel(soft));
        kept = readtable(fullfile(run_dir, "kept_" + run_name(run_dir) + ".csv"), TextType="string");
        retune_say_rev1(app, "Step 3: round " + round_k + " solved in " + took(toc(t_round)) + "; " + height(kept) + ...
            " records kept in place");
        core_kept = kept.radar_id;
        if any(string(kept.Properties.VariableNames) == "optional")
            opt = kept.optional;
            if ~islogical(opt)
                opt = ismember(lower(string(opt)), ["true", "1"]);
            end
            core_kept = kept.radar_id(~opt);   % optional movers kept in place aren't stuck
        end
        if isempty(core_kept) || round_k > ps.max_blocker_rounds
            break
        end
        t_unblock = tic;
        ud = retune_step3_unblock_rev1([], lb_file=lb, gmf_file=clean, states=states, states_tag=states_tag, settings_file=ga_settings, ...
            phase=ps.unblock_phase, blocker_families=ps.blocker_families, blocker_phases=ps.blocker_phases, ...
            whatif_bands_mhz=ps.whatif_bands_mhz, out_root=d3, lb_label=rel(lb));
        U = readtable(fullfile(ud, "unblock_" + run_name(ud) + ".csv"), TextType="string");
        retune_say_rev1(app, "Step 3: unblock report in " + took(toc(t_unblock)));
        stuck = contains(U.radar_ids, core_kept);
        add = unique(U.detail(stuck & U.lever == "blocker_moves" & U.frees & ismember(U.blocker_type, ps.blocker_radar_types)));
        add = setdiff(add, blockers.radar_id);
        if isempty(add)
            break
        end
        blockers = [blockers; table(add(:), b_lo * ones(numel(add), 1), b_hi * ones(numel(add), 1), ...
            VariableNames=blockers.Properties.VariableNames)]; %#ok<AGROW> a few rounds
    end
    final = run_name(run_dir);
    outs = string(fullfile(run_dir, {dir(fullfile(run_dir, "*.csv")).name}))';
    stage_record_rev1([], m3, h3, rel(outs));
    writelines(final, fullfile(rev_dir, "final_plan_run.txt"));
    retune_say_rev1(app, "Step 3_plans: done in " + took(toc(t3)));
end

% ---- Summary -------------------------------------------------------------------
final = strtrim(readlines(fullfile(rev_dir, "final_plan_run.txt"), EmptyLineRule="skip"));
fd = fullfile(d3, final);
% Step 3i: the final plan's I/N at its own frequencies. Step 3 checks the
% separations it was given, which the ceiling and any cap at today's
% separation lower, so a plan can pass there and still exceed the criterion.
ev = replace(lb, ".csv", "_evaluated.csv");
vi = struct(run_dir=fd, eval_csv=ev, gmf_file=clean, config_dir=cfg_dir);
plan_files = string(fullfile(fd, {dir(fullfile(fd, "plan_" + final + "*.csv")).name}))';
hi = in_hash(work, [ev; clean; cfg_files; plan_files; pins; code("retune_plan_interference_rev1"); code("plan_interference_check_rev1")], vi);
int_csv = fullfile(fd, "plan_interference_summary_" + final + ".csv");
stage(app, work, "3i_plan_interference", hi, fd, opts.force, @() call_plain(@retune_plan_interference_rev1, vi), int_csv);
out = struct(rev_dir=rev_dir, clean_csv=clean, maritime_compare_csv=maritime_csv, link_budget_csv=lb, ...
    plan_step1_csv=fullfile(fd, "plan_" + final + "_step1.csv"), plan_step2_csv=fullfile(fd, "plan_" + final + "_step2.csv"), ...
    kept_csv=fullfile(fd, "kept_" + final + ".csv"), blockers=readtable(fullfile(fd, "extra_step1_" + final + ".csv"), TextType="string"), ...
    interference_csv=int_csv, summary=readlines(fullfile(fd, "run_summary.txt"), EmptyLineRule="skip"));
% Histogram of the final assignments (Nick, December 15, 2026): saved beside the plan.
hist_png = fullfile(fd, "plan_histogram_" + final + ".png");
if ps.step3_engine == "cpsat"
    % The standard format (Nick, December 31, 2026): today and after, with the two key numbers.
    retune_run_histogram_rev1([], run_dir=fd, cpsat=cps, name="Final plan", split=ps.histogram_split, force=true);
    retune_say_rev1(app, "Plan histogram: " + rel(hist_png));
else
    % Axis from the two steps' bands; split at the top of the band being cleared.
    band = @(ph, k) str2double(settings.value(settings.setting == ph + "_" + k));
    axis_mhz = [min(band(ps.step1_phase, "from_lo_mhz"), band(ps.step2_phase, "from_lo_mhz")), ...
        max([band(ps.step1_phase, "to_hi_mhz"), band(ps.step2_phase, "to_hi_mhz"), band(ps.step1_phase, "from_hi_mhz")])];
    % Widen to the plan's own frequencies (the CP-SAT baseline may put a NEXRAD
    % above the phase bands); 10 MHz steps.
    p2 = readtable(out.plan_step2_csv, TextType="string");
    f_all = [p2.current_freq_mhz; p2.new_freq_mhz];
    axis_mhz = [min(axis_mhz(1), 10 * floor(min(f_all) / 10)), max(axis_mhz(2), 10 * ceil(max(f_all) / 10))];
    hs = plot_plan_histogram_rev1([], out.plan_step1_csv, out.plan_step2_csv, hist_png, axis_mhz=axis_mhz, ...
        split_mhz=band(ps.step1_phase, "from_hi_mhz"), title="Rev " + opts.rev + ", " + states_tag + ": frequency assignments after the plan");
    retune_say_rev1(app, "Plan histogram: " + rel(hist_png) + " (" + hs.n_stayed_low + " stayed below 2800 MHz, " + ...
        hs.n_stayed_high + " at or above 2800 MHz didn't move, " + hs.n_moved + " moved)");
end
out.histogram_png = hist_png;
[~, gname, gext] = fileparts(opts.gmf_xlsx);
[~, iname, iext] = fileparts(opts.inputs_xlsx);
% The workbook's plans are separate solves (red team 2026-12-31 RT-08).
wp_line = strings(0, 1);
if ~isempty(ps.workbook_plans)
    wp_line = "plans in the workbook: " + strjoin(ps.workbook_sheets(:) + "=" + ps.workbook_plans(:), "; ") + ...
        ". A scenario is a separate solve from the final plan: without a seed, the same settings can give other frequencies";
end
writelines(["DRAFT//PRE-DECISIONAL"; "rev " + opts.rev + "; GMF " + gname + gext + "; inputs " + iname + iext + ...
    "; pipeline code " + extractBefore(env.code_commit + "       ", 8); "final plan: " + final; wp_line; out.summary], ...
    fullfile(rev_dir, "pipeline_summary.txt"));
% Step 4: Excel workbook of the link budget pairs and the plans'
% frequencies (setting workbook_plans). After the summary, so a workbook
% that can't be written doesn't hide a finished plan.
if ~isempty(ps.workbook_plans)
    d4 = fullfile(rev_dir, "workbook");
    if ~isfolder(d4), mkdir(d4); end
    wx = fullfile(d4, "link_budget_and_frequencies_" + run2 + ".xlsx");
    cap_from = Inf;
    if cps.gmf_cap == "radar"
        cap_from = max(0, cps.gmf_cap_from_mhz);      % NaN (every row) gives 0
    end
    vw = struct(file=wx, gmf_file=clean, lb_file=lb, gain_file=ms, config_dir=cfg_dir, sheets=ps.workbook_sheets', ...
        run_dirs=workbook_run_dirs(ps.workbook_plans, fd, d3), groups=ps.workbook_groups, screen_in_db=ps.workbook_screen_in_db, ...
        ceiling_mhz=cps.calculated_ceiling_mhz, cap_from_mhz=cap_from, margin_mhz=ps.workbook_margin_mhz, states=states, page_header=ps.workbook_page_header, ...
        todays_pairs=cps.todays_separation_pairs);
    in4 = arrayfun(@(d) plan_outputs(d), vw.run_dirs, UniformOutput=false);
    hw = in_hash(work, [clean; ev; replace(lb, ".csv", "_systems.csv"); split_files(ms, variant); cfg_files; vertcat(in4{:}); pins; ...
        code("retune_workbook_rev1"); code("link_budget_pair_rows_rev1"); code("plan_frequency_rows_rev1"); ...
        code("check_workbook_against_plan_rev1"); code("listed_radar_pairs_rev1"); code("listed_pairs_in_run_rev1"); code("write_retune_workbook_rev1"); code("format_workbook_rev1"); ...
        code("workbook_group_names_rev1"); code("sheet_name_problem_rev1"); code("replace_file_rev1")], vw);
    stage(app, work, "4_workbook", hw, d4, opts.force, @() call_plain(@retune_workbook_rev1, vw), wx);
    out.workbook = wx;
end
retune_say_rev1(app, "Done in " + took(toc(t_total)) + ". Final plan: " + rel(fd));
end

% ---- local helpers ---------------------------------------------------------------

function d = workbook_run_dirs(plans, final_dir, d3)
% Step 3 run folder of each workbook plan: the final plan, or a scenario
% that has a plan. scenarios_summary.csv records the folder as it was when
% the scenario ran; in a rev folder that has moved, the run is in
% step3/scenarios/<scenario> under its own name.
d = strings(1, numel(plans));
f = fullfile(d3, "scenarios", "scenarios_summary.csv");
S = table(strings(0, 1), strings(0, 1), strings(0, 1), VariableNames=["scenario", "run_dir", "status"]);
if any(plans ~= "final") && isfile(f)
    S = read_ga_settings_like(f);
end
for k = 1:numel(plans)      % a few plans
    if plans(k) == "final"
        d(k) = final_dir;
        continue
    end
    i = find(S.scenario == plans(k));
    if ~isscalar(i)
        error("retune:pipeline", "workbook_plans names %s, but scenarios_summary.csv doesn't list it once.", plans(k));
    end
    r = fillmissing(S.run_dir(i), "constant", "");
    name = split(replace(r, "\", "/"), "/");
    d(k) = fullfile(d3, "scenarios", plans(k), name(end));
    if name(end) == "" || ~isfile(fullfile(d(k), "plan_" + name(end) + ".csv"))
        error("retune:pipeline", "workbook_plans names %s, but that scenario has no plan (status: %s).", plans(k), fillmissing(S.status(i), "constant", "none"));
    end
end
end

function f = plan_outputs(d)
% The files of a run folder that the workbook reads.
[~, r] = fileparts(d);
f = fullfile(d, ["plan_"; "edges_"; "margin_"] + r + ".csv");
f = f(isfile(f));
end

function call_plain(fn, v)
% Call a function with the struct fields as name-value arguments (headless).
args = namedargs2cell(v);
fn([], args{:});
end

function [ids, purpose] = case_ids(cases_csv)
% case_id and purpose ("criterion" or "screen") columns of the
% link_budget_cases sheet (none when there is no sheet).
ids = strings(0, 1); purpose = strings(0, 1);
if cases_csv ~= ""
    T = read_ga_settings_like(cases_csv);
    ids = strtrim(T.case_id);
    purpose = repmat("criterion", numel(ids), 1);
    if ismember("purpose", string(T.Properties.VariableNames))
        p = lower(strtrim(fillmissing(T.purpose, "constant", "")));
        purpose(p == "screen") = "screen";
    end
end
end

function T = read_ga_settings_like(f)
io = detectImportOptions(f, Delimiter=",", VariableNamingRule="preserve");
io.VariableNamesLine = 1;
io.DataLines = [2 Inf];
io = setvartype(io, "string");
T = readtable(f, io);
end

function call(fn, app, env, v) %#ok<INUSL> app only for progress lines
% Call a step function with the struct fields as name-value arguments.
% Steps run headless ([]); progress goes through retune_say_rev1.
args = namedargs2cell(v);
fn([], env, args{:});
end

function f = code_file(deployed, code_root, name)
% A step's code file (running from source); none in the compiled app.
if deployed
    f = strings(0, 1);
else
    f = fullfile(code_root, "src", "pipeline", name + ".m");
end
end

function h = stage_inputs_hash(work, files, settings, deployed, deps, code_commit, code_root)
% Stage hash (retune_stage_hash_rev1): input files, settings, and all the
% code. From source, the code is every .m file of this repo's src
% (retune_code_hash_rev1); in the compiled app, the build's commits (the
% pipeline code and every dependency) stand in for it.
persistent code_hash code_key
if deployed
    c = [code_commit; deps.name + "@" + deps.commit]';
else
    if isempty(code_key) || code_key ~= code_root
        code_hash = retune_code_hash_rev1([], code_root);   % once per run
        code_key = code_root;
    end
    c = code_hash;
end
h = retune_stage_hash_rev1([], work, files, settings, c);
end

function s = merge(a, b)
for f = string(fieldnames(b))'
    a.(f) = b.(f);
end
s = a;
end

function stage(app, work, name, h, folder, force, fn, must_exist, wb_files, fn_lookup)
% Run fn unless the stage already ran with the same inputs; record its CSV
% outputs. A stage given wb_files (paths relative to the work folder) also
% saves those files, the least data it needs to skip its expensive part,
% in a stage workbook (stage_<name>_<rev>.xlsx in the rev folder); a run
% that finds a workbook made with the same inputs unpacks the files and
% runs fn_lookup(files) instead of fn.
arguments
    app
    work
    name
    h
    folder
    force
    fn
    must_exist
    wb_files (:, 1) string = strings(0, 1)
    fn_lookup = []
end
m = fullfile(fileparts(folder), "stage_" + name + ".csv");
wb = stage_workbook_file(folder, name);
if ~force && stage_up_to_date_rev1([], m, h)
    retune_say_rev1(app, "Step " + name + ": inputs unchanged, skipped");
    if ~isempty(wb_files)
        save_workbook(app, wb, m, h, work, name, wb_files);
    end
    return
end
lookup = strings(0, 1);
if ~force && ~isempty(wb_files)
    [restored, lookup] = stage_workbook_restore_rev1([], wb, m, h, work);
    if restored
        retune_say_rev1(app, "Step " + name + ": using " + rel_name(wb, work) + " (same inputs)");
    end
end
retune_say_rev1(app, "Step " + name + ": running");
t_stage = tic;
before = dir(folder);
if isempty(lookup)
    fn();
else
    fn_lookup(lookup);
end
after = dir(folder);
new = setdiff(string({after.name}) + "|" + string([after.datenum]), string({before.name}) + "|" + string([before.datenum]));
names = extractBefore(new, "|");
names = names(~startsWith(names, "."));
outs = fullfile(folder, names(:));
outs = outs(isfile(outs) & endsWith(outs, ".csv"));
if ~isfile(must_exist)
    error("retune:pipeline", "Step %s didn't write %s.", name, must_exist);
end
stage_record_rev1([], m, h, replace(erase(unique([outs; must_exist]), work + filesep), "\", "/"));
retune_say_rev1(app, "Step " + name + ": done in " + took(toc(t_stage)));
if ~isempty(wb_files)
    save_workbook(app, wb, m, h, work, name, wb_files);
end
end

function wb = stage_workbook_file(folder, name)
% Stage workbook in the rev folder: stage_<name>_<rev folder name>.xlsx.
rev_dir = fileparts(folder);
[~, rn] = fileparts(rev_dir);
wb = fullfile(rev_dir, "stage_" + name + "_" + rn + ".xlsx");
end

function save_workbook(app, wb, m, h, work, name, files)
% Write the stage workbook unless it already holds this run's data.
if stage_workbook_hash_rev1([], wb) == h
    return
end
missing = files(~isfile(fullfile(work, files)));
if ~isempty(missing)
    retune_say_rev1(app, "Step " + name + ": no workbook saved; missing " + strjoin(missing, ", ") + " (rerun with force to write it)");
    return
end
t = tic;
stage_workbook_write_rev1([], wb, m, work, only=files);
retune_say_rev1(app, "Step " + name + ": saved " + rel_name(wb, work) + " in " + took(toc(t)));
end

function r = rel_name(f, work)
r = replace(erase(string(f), work + filesep), "\", "/");
end

function s = took(sec)
% Elapsed time for the log: seconds under 2 min, minutes under 2 h, then hours.
if sec < 120
    s = sprintf("%.0f s", sec);
elseif sec < 7200
    s = sprintf("%.1f min", sec/60);
else
    s = sprintf("%.2f h", sec/3600);
end
end

function f = split_files(main, variant)
% A split CSV and its companion files. Files of the variant (for example
% the synchronized gain, step2_mag_<run>_<variant>*.csv) share the prefix
% of the main file, so they are left out unless main is the variant file.
[folder, name, ext] = fileparts(main);
f = [main; string(fullfile(folder, {dir(fullfile(folder, name + "_*" + ext)).name}))'];
f = f(~contains(f, "_sample"));
if ~contains(name, "_" + variant)
    f = f(~contains(f, "_" + variant));
end
end

function n = run_name(d)
[~, n] = fileparts(d);
n = string(n);
end

function f = find_input(f, work, what)
% Absolute path of an input file, given relative to the current folder or the work folder.
if isfile(f)
    s = dir(f);
    f = string(fullfile(s(1).folder, s(1).name));
elseif isfile(fullfile(work, f))
    f = fullfile(work, f);
else
    error("retune:pipeline", "%s not found: %s", what, f);
end
end

function f = abs_folder(f)
if ~isfolder(f)
    mkdir(f);
end
s = dir(f);
f = s(1).folder;
end
