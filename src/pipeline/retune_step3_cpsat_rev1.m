function run_dir = retune_step3_cpsat_rev1(app, opts)
%retune_step3_cpsat_rev1  Step 3 with CP-SAT: one solve under the CP-SAT settings.
%
%   run_dir = retune_step3_cpsat_rev1(app, Name=Value) builds the problem
%   (cpsat_problem_rev1) and records (cpsat_records_rev1), solves them with
%   cpsat_assign_rev1 in the settings' mode, checks the plan with
%   check_plan_switch_order_rev1 (its own code, replaying the switch
%   order), and writes the plan in the step 3 layout, so the pipeline's
%   summary and histogram read it as they read the exact search's plans:
%
%     plan_<run>_step1.csv, plan_<run>_step2.csv  every record: radar_id,
%         moving, current_freq_mhz, new_freq_mhz, moved, released, kept,
%         step, switch_seq (step 1: today to after step 1; step 2: after
%         step 1 to final)
%     plan_<run>.csv          the full plan (mover, kept, released, core)
%     edges_<run>.csv, records_<run>.csv, cpsat_status_<run>.json
%     kept_<run>.csv          core records left in place
%     extra_step1_<run>.csv   empty (no blocker rounds)
%     run_summary.txt
%
%   With the setting baseline = nexrad_clear_single_move, two solves:
%   stage A (cpsat_nc_stage_a_rev1, settings mode) plans the ATC
%   frequencies with every NEXRAD clear of the ATC band and the guard band
%   profile as goals; stage B (cpsat_nc_stage_b_rev1, nc_stage_b_mode)
%   keeps those ATC frequencies and moves each NEXRAD once, down toward
%   nc_floor_mhz, NEXRAD first. The plan is stage B's; stage A's is written
%   as plan_<run>_stage_a.csv.
%
%   With the setting waves_last too, a third solve: stage C
%   (cpsat_nc_stage_c_rev1) lets every radar move again, holds every goal
%   but the waves at the stage B plan's value, and finds the fewest switch
%   waves. The plan is then stage C's, and stage B's is written as
%   plan_<run>_stage_b.csv.
%
%   baseline=true (the pipeline's baseline step 3 only) solves with the
%   cpsat settings baseline_workers and baseline_seed, so the plan
%   repeats; scenarios leave it false.
%
%   Name-value arguments: lb_file, gmf_file, states (empty: all),
%   settings_file (GA settings), cpsat_file (CP-SAT settings), step1_phase,
%   step2_phase, out_root, label, lb_label, margin_eval_file, lb_adjust,
%   neighbor_dir, config_dir.
%
%   With the setting atc_emission_band_mhz, config_dir names the folder
%   with tx_emission_masks_rev1.csv (radar_type, delta_f_mhz,
%   attenuation_db). Every ATC record's edges at its final frequency are
%   checked on the curve (check_atc_edges_rev1) and written to
%   atc_edges_<run>.csv and the plan's edge_lo_mhz and edge_hi_mhz. Only a
%   core record left in place may be outside the band; the summary and the
%   status json (atc_outside_band) count those. The summary counts the core records of
%   core_band_mhz and the ones only over the band edge apart.
%
%   neighbor_dir ("" for none): the run folder of a finished or failed run
%   (a scenario's looser neighbor). Its plans become solver hints (stage A
%   from its stage A plan, the final solve from its final plan); hints
%   change only how fast a plan is found. When the stage A problem (or,
%   without stage A, the one solve) is nested in the neighbor's
%   (cpsat_nesting_rev1: same records and goals, ranges inside, rows at
%   least as large; same mode; no soft rows in either), the neighbor's
%   proven goal bounds go to the solver; if the neighbor's same stage
%   was proven infeasible, this run stops with
%   retune:cpsatImpliedInfeasible without solving. The edges and the
%   records of each solve are written before it, so a run that finds no
%   plan can still be a neighbor.
%
%   The plan also gets its switch waves (switch_waves_rev1, checked by
%   check_switch_waves_rev1): plan columns switch_wave and switch_cluster,
%   waves_<run>.csv (radars per wave, by family), switch_rules_<run>.csv,
%   a summary line, and switch_waves in the status json.
%
%   Errors: retune:cpsatStep3 (the check or the wave check finds a failure),
%   retune:cpsatImpliedInfeasible.
%
%   Built-ins: readtable, writetable, jsonencode, datetime.
arguments (Input)
    app
    opts.lb_file (1, 1) string
    opts.gmf_file (1, 1) string
    opts.states (1, :) string = string.empty
    opts.settings_file (1, 1) string
    opts.cpsat_file (1, 1) string
    opts.step1_phase (1, 1) string
    opts.step2_phase (1, 1) string
    opts.out_root (1, 1) string
    opts.label (1, 1) string = ""
    opts.lb_label (1, 1) string = ""
    opts.margin_eval_file (1, 1) string = ""
    opts.lb_adjust struct = struct([])
    opts.neighbor_dir (1, 1) string = ""
    opts.baseline (1, 1) logical = false
    opts.limits_file (1, 1) string = ""
    opts.first_groups_file (1, 1) string = ""
    opts.config_dir (1, 1) string = ""
end
arguments (Output)
    run_dir {mustBeText, mustBeNonempty, mustBeFolder}    % the run's folder
end
c = read_cpsat_settings_rev1(app, opts.cpsat_file);
first = table();
if c.first_goal == "on"
    if opts.first_groups_file == "" || ~isfile(opts.first_groups_file)
        error("retune:cpsatStep3", "first_goal is on but no first_groups_file was given.");
    end
    fio = detectImportOptions(opts.first_groups_file, Delimiter=",", TextType="string");
    need = ["record_id", "group", "weight"];
    if ~all(ismember(need, string(fio.VariableNames)))
        error("retune:cpsatStep3", "first_groups_file needs columns %s.", strjoin(need, ", "));
    end
    fio = setvartype(fio, ["record_id", "group"], "string");
    fio = setvartype(fio, "weight", "double");     % a header-only file reads as text otherwise (red team RT-05)
    first = readtable(opts.first_groups_file, fio);
    if height(first) == 0
        error("retune:cpsatStep3", "first_groups_file has no rows: %s", opts.first_groups_file);
    end
    if any(~isfinite(first.weight) | first.weight < 0 | first.weight ~= round(first.weight))
        error("retune:cpsatStep3", "first_groups_file weights must be whole numbers of at least 0.");
    end
end
if c.channel_limits == "on"
    if opts.limits_file == "" || ~isfile(opts.limits_file)
        error("retune:cpsatStep3", "channel_limits is on but no channel_limits sheet was given.");
    end
    c.limits = read_channel_limits_rev1(app, opts.limits_file);
end
% Serial, key and name columns are read as text whatever the first rows
% hold: a plain readtable guesses types from a sample, and a column that is
% blank there (merged_serials) came back numeric, all NaN (red team
% 2026-12-18 RT-13). Built-ins: detectImportOptions, setvartype.
gio = detectImportOptions(opts.gmf_file, Delimiter=",", TextType="string");
gv = string(gio.VariableNames);
text_cols = gv(~cellfun(@isempty, regexp(gv, "(serials?|_key|_group|^blank_(note|kind|condition|sectors_deg|target|source_serial)|^(agency|city|state|radar_type|family|equip_name))$", "once")));
if ~isempty(text_cols)
    gio = setvartype(gio, text_cols, "string");
end
gmf = readtable(opts.gmf_file, gio);
all_ids = string(gmf.gmf_serial);
if ~isempty(opts.states)
    gmf = gmf(ismember(gmf.state, opts.states), :);
end
[c.todays_separation_pairs, pairs_out] = listed_pairs_in_run_rev1(app, c.todays_separation_pairs, all_ids, string(gmf.gmf_serial), "retune:cpsatStep3");
if c.separation == "calculated"
    % The calculated separation only, at most the ceiling, with no GMF cap
    % (Nick, December 18, 2026); rows from the link budget's evaluated
    % pairs file beside opts.lb_file.
    if c.gmf_cap ~= "record" && ~isfinite(c.gmf_cap_from_mhz)
        error("retune:cpsatStep3", "separation calculated takes a GMF cap only on rows from gmf_cap_from_mhz; set gmf_cap to record or set gmf_cap_from_mhz (got %s).", c.gmf_cap);
    end
    ef = extractBefore(opts.lb_file, strlength(opts.lb_file) - 3) + "_evaluated.csv";
    if ~isfile(ef) && isfile(ef + ".gz")
        ef = ef + ".gz";
    end
    lb = calculated_separation_rows_rev1(app, ef, c.calculated_ceiling_mhz);
else
    lb = readtable(opts.lb_file, TextType="string", Delimiter=",");
end
lb = lb(ismember(string(lb.tx_gmf_serial), string(gmf.gmf_serial)) & ismember(string(lb.rx_gmf_serial), string(gmf.gmf_serial)), :);
ga = read_ga_settings_rev1(app, opts.settings_file);
if ~isempty(opts.lb_adjust)
    lb = scenario_link_budget_rev1(app, lb, opts.lb_adjust);    % a scenario's own ceiling or added margin
end
[P, E, info] = cpsat_problem_rev1(app, gmf, lb, ga, c, opts.step1_phase, opts.step2_phase);
edge_rule = all(isfinite(c.atc_emission_band_mhz));
if edge_rule
    cf = fullfile(opts.config_dir, "tx_emission_masks_rev1.csv");
    if opts.config_dir == "" || ~isfile(cf)
        error("retune:cpsatStep3", "atc_emission_band_mhz needs config_dir with tx_emission_masks_rev1.csv.");
    end
    cio = setvartype(detectImportOptions(cf, Delimiter=","), "radar_type", "string");
    curves = readtable(cf, cio);
    at = P.family == c.atc_family;
    c.atc_range = atc_channel_range_rev1(app, curves, P.radar_type(at), c.atc_emission_band_mhz, c.atc_edge_att_db);
end
[R, m] = cpsat_records_rev1(app, P, c);
if height(c.limits) > 0
    % limits for records outside this run (another state) don't apply
    c.limits = c.limits(ismember(string(c.limits.record_id), string(R.record_id)), :);
end
if height(c.limits) > 0 && c.baseline ~= "nexrad_clear_single_move"
    R = apply_channel_limits_rev1(app, R, c.limits, nexrad=m.nex, mover_step=max([R.step(m.nex); 1]), ...
        floor_mhz=c.limits_floor_mhz);
end
% Best-effort margin pairs (setting margin_mhz above 0).
M = table();
if c.margin_mhz > 0
    if opts.margin_eval_file == ""
        error("retune:cpsatStep3", "margin_mhz is %g but no margin link budget list was given (case %s).", c.margin_mhz, c.margin_case);
    end
    M = cpsat_margin_rows_rev1(app, P, E, opts.margin_eval_file, c.margin_mhz, c.margin_w, c.nexrad_family);
    [~, pa] = ismember(M.a, string(P.radar_id)); [~, pb] = ismember(M.b, string(P.radar_id));
    fam = sort([string(P.family(pa)), string(P.family(pb))], 2);
    M.pair_type = fam(:, 1) + "-" + fam(:, 2);
end
soft_of = @(T, lv) addvars(T(:, ["a", "b", "soft_mhz", "w_soft"]), lv * ones(height(T), 1), NewVariableNames="level");
nc = c.baseline == "nexrad_clear_single_move";
tag = c.mode;
if nc, tag = "nc"; end
run_id = string(datetime("now", Format="yyyyMMdd_HHmm")) + "_cpsat_" + tag + opts.label;
run_dir = fullfile(opts.out_root, run_id);
if ~isfolder(run_dir), mkdir(run_dir); end
t0 = tic;
% The pipeline's baseline run takes baseline_workers and baseline_seed;
% every other call (scenarios) keeps workers and no seed.
n_workers = c.workers;
seed = -1;
dtime = 0;
n_seconds = c.seconds;
if opts.baseline
    if isfinite(c.baseline_workers)
        n_workers = c.baseline_workers;
    end
    seed = c.baseline_seed;
    dtime = c.baseline_dtime;
    if isfinite(c.baseline_seconds)
        n_seconds = c.baseline_seconds;
    end
end
mode_final = c.mode;
rows = renamevars(E, ["tx", "rx"], ["a", "b"]);
writetable(E, fullfile(run_dir, "edges_" + run_id + ".csv"));    % before the solve (neighbor_dir)
nb = neighbor_files(opts.neighbor_dir);
% solver code version: a neighbor solved by other code isn't used for bounds (red team RT-02)
solver = file_sha256_rev1(app, fullfile(fileparts(fileparts(fileparts(mfilename("fullpath")))), "python", ...
    "cpsat_assign_rev1.py"), normalize_eol=true);
nb_note = strings(0, 1); bounds_used = zeros(0, 1);
flex_lv = zeros(1, 0);
first_note = "";
Sa = []; Sc = []; lv_c = struct(cross=NaN, waves=NaN);
waves_after = nc && c.waves_last && c.flex_goals ~= "off";
if nc
    [Ra, m] = cpsat_nc_stage_a_rev1(app, R, P, E, m, c);
    soft_a = table();
    if height(M) > 0
        lv_a = top_level(Ra) + 1;
        if c.margin_rank == "same_family_first"
            % margin between ATC records right after the NEXRAD-clear goal
            % (level 3), before the guard band levels
            lv_a = 4;
            Ra = cpsat_insert_level_rev1(app, Ra, lv_a);
        end
        soft_a = soft_of(M(M.stage == "A", :), lv_a);
        if c.margin_rank == "pairs_first"
            % the three groups of pairs right after the NEXRAD-clear goal,
            % before the guard band levels (Nick, December 31, 2026)
            for q = 1:3, Ra = cpsat_insert_level_rev1(app, Ra, 4); end
            soft_a = soft_of(M, 4);
            soft_a.level = 4 + pair_group(M, c.nexrad_family);
        end
    end
    if c.flex_goals ~= "off" || c.first_goal == "on"
        if c.mode ~= "ordered"
            error("retune:cpsatSettings", "flex_goals and first_goal need stage A in mode ordered (got %s).", c.mode);
        end
        % after every other stage A goal, the margin included (Nick, December 17, 2026)
        [Ra, flex_lv, first_note] = add_flex_levels(Ra, gmf, m.atc & m.mv, max([top_level(Ra); soft_a_level(soft_a)]) + 1, c, first, P, waves_after);
    end
    fa = fullfile(run_dir, "records_" + run_id + "_stage_a.csv");
    writetable(Ra, fa);
    writelines(jsonencode(struct(mode=c.mode, n_soft=height(soft_a), solver=solver)), fullfile(run_dir, "inputs_" + run_id + "_stage_a.json"));
    [Ra, bnd, note] = use_neighbor(nb, "stage_a", Ra, fa, E, c.mode, height(soft_a), solver);
    nb_note(end + 1) = "stage A: " + note;
    Sa = cpsat_assign_rev1(app, Ra, rows, mode=c.mode, seconds=n_seconds, ...
        max_rounds=c.max_rounds, workers=n_workers, seed=seed, dtime=dtime, work_folder=fullfile(run_dir, "work_stage_a"), soft_rows=soft_a, ...
        bounds=bnd);
    bounds_used = Sa.bounds_applied;
    writelines(jsonencode(struct(status=Sa.status, objective=Sa.objective, bound=Sa.bound, objective2=Sa.objective2, ...
        bound2=Sa.bound2, levels=Sa.levels, mode=c.mode)), fullfile(run_dir, "cpsat_status_" + run_id + "_stage_a.json"));
    pa = P;
    pa.new_freq_mhz = Sa.plan.new_freq_mhz;
    pa.moved = Sa.plan.moved; pa.released = Sa.plan.released; pa.switch_seq = Sa.plan.switch_seq;
    writetable(pa, fullfile(run_dir, "plan_" + run_id + "_stage_a.csv"));
    R = cpsat_nc_stage_b_rev1(app, Ra, Sa.plan, m, c);
    mode_final = c.nc_stage_b_mode;
end
soft_f = table();
if height(M) > 0
    Mf = M;
    if nc
        Mf = M(M.stage == "B", :);
        if ismember(c.margin_rank, ["same_family_first", "pairs_first"])
            % the pairs between ATC records too: their frequencies are set,
            % but this solve sets the switch order (red team 2026-12-25 F4)
            Mf = M;
        end
    end
    lv = top_level(R) + 1;
    if nc && ismember(c.margin_rank, ["before_floor", "same_family_first"])
        % margin before pushing NEXRAD toward the floor: the floor level moves after it
        lv = 4;
        R = cpsat_insert_level_rev1(app, R, lv);
    end
    if c.margin_rank == "pairs_first"
        % before the count of NEXRAD at or below nc_keep_at_or_below_mhz
        lv = 3;
        for q = 1:3, R = cpsat_insert_level_rev1(app, R, lv); end
    end
    soft_f = soft_of(Mf, lv);
    if ~nc && c.margin_rank == "same_family_first"
        % one solve with every NEXRAD held: one level per group of pairs,
        % after the first two goals (core and second records, guard band)
        soft_f.level = lv + pair_group(Mf, c.nexrad_family);
    end
    if c.margin_rank == "pairs_first"
        soft_f.level = lv + pair_group(Mf, c.nexrad_family);
    end
    if nc && c.margin_rank == "same_family_first"
        % ATC to ATC, then NEXRAD to NEXRAD, then the pairs of unlike radars
        R = cpsat_insert_level_rev1(app, cpsat_insert_level_rev1(app, R, lv), lv);
        soft_f.level(Mf.pair_type == c.nexrad_family + "-" + c.nexrad_family) = lv + 1;
        soft_f.level(Mf.stage == "B" & Mf.pair_type ~= c.nexrad_family + "-" + c.nexrad_family) = lv + 2;
    end
end
if (c.flex_goals ~= "off" || c.first_goal == "on") && ~nc
    if mode_final ~= "ordered"
        error("retune:cpsatSettings", "flex_goals and first_goal need mode ordered (got %s).", mode_final);
    end
    % one solve sets every mover's frequency, so every mover carries the weights (red team RT-04)
    [R, flex_lv, first_note] = add_flex_levels(R, gmf, m.mv, max(top_level(R), soft_a_level(soft_f)) + 1, c, first, P, false);
end
ff = fullfile(run_dir, "records_" + run_id + ".csv");
writetable(R, ff);
writelines(jsonencode(struct(mode=mode_final, n_soft=height(soft_f), solver=solver)), fullfile(run_dir, "inputs_" + run_id + ".json"));
if nc
    [R, ~, note] = use_neighbor(nb, "final_hints_only", R, ff, E, mode_final, height(soft_f), solver);    % stage B rests on stage A's plan
else
    [R, bnd, note] = use_neighbor(nb, "final", R, ff, E, mode_final, height(soft_f), solver);
end
nb_note(end + 1) = "final: " + note;
if nc
    bnd = table();
end
S = cpsat_assign_rev1(app, R, rows, mode=mode_final, seconds=n_seconds, ...
    max_rounds=c.max_rounds, workers=n_workers, seed=seed, dtime=dtime, work_folder=fullfile(run_dir, "work"), soft_rows=soft_f, bounds=bnd);
if ~nc
    bounds_used = S.bounds_applied;
end
Sb = S; Rb = R; mode_b = mode_final; c_note = strings(0, 1); soft_c = table();
if waves_after && any(R.step > 0)
    % fewest waves after every other goal (Nick, December 31, 2026)
    pb = P;
    pb.new_freq_mhz = S.plan.new_freq_mhz;
    pb.moved = S.plan.moved; pb.released = S.plan.released; pb.switch_seq = S.plan.switch_seq;
    writetable(pb, fullfile(run_dir, "plan_" + run_id + "_stage_b.csv"));
    soft_all = soft_f;
    if height(M) > 0 && ~ismember(c.margin_rank, ["same_family_first", "pairs_first"])
        % stage B holds only the pairs with a NEXRAD; the ATC pairs get a
        % level of their own here, or the last solve could lose them
        lv = max([top_level(R); soft_f.level]) + 1;
        soft_all = [soft_f; soft_of(M(M.stage == "A", :), lv)];
    end
    [R, soft_c, lv_c] = cpsat_nc_stage_c_rev1(app, Ra, Rb, soft_all, m);
    writetable(R, fullfile(run_dir, "records_" + run_id + "_stage_c.csv"));
    try
        Sc = cpsat_assign_rev1(app, R, rows, mode=c.mode, seconds=n_seconds, max_rounds=c.max_rounds, workers=n_workers, ...
            seed=seed, dtime=dtime, work_folder=fullfile(run_dir, "work_stage_c"), soft_rows=soft_c, ...
            hold_plan=S.plan, steps_clear=true);
        if height(M) > 0
            % the margin pairs counted apart from the solver, before and after
            nb_met = met_by_group(app, P, Sb.plan, Rb, mode_b, M, c.nexrad_family);
            nc_met = met_by_group(app, P, Sc.plan, R, c.mode, M, c.nexrad_family);
            if any(nc_met < nb_met)
                error("retune:cpsatStep3", "stage C meets fewer margin pairs (%s) than stage B (%s)", strjoin(string(nc_met), ", "), strjoin(string(nb_met), ", "));
            end
        end
    catch e
        % hours of solving aren't lost to the last goal: keep stage B's plan
        c_note = "stage C failed, so the plan is stage B's and the switch waves weren't solved: " + e.message;
        warning("retune:cpsatStageC", "%s", c_note);
        Sc = []; R = Rb;
    end
    if ~isempty(Sc)
        S = Sc;
        mode_final = c.mode;
    end
end
if nc && c.waves_last && ~waves_after
    c_note = "waves_last has no effect: flex_goals is off";
end
if waves_after && ~isempty(Sa)
    e = Sa.levels(arrayfun(@(x) x.level == 3, Sa.levels));
    if ~isempty(e) && ~(e.objective == 0)
        c_note(end + 1, 1) = sprintf("stage A didn't clear every NEXRAD of the ATC band (level 3: %g); the last solve may change that count", e.objective);
    end
end
moved = S.plan.moved == 1;
rel = S.plan.released == 1;
fin = S.plan.new_freq_mhz;
kept = m.mv & ~moved & ~rel;
plan = P;
plan.step(m.mv) = R.step(m.mv);
plan.mover = double(m.mv);
plan.core = double(m.core);
plan.kept = double(kept);
plan.released = double(rel);
plan.new_freq_mhz = fin;
plan.switch_seq = S.plan.switch_seq;
edge_text = strings(0, 1); n_outside = NaN; n_edge = [NaN NaN];
if edge_rule
    % Independent check of the ATC edges on the final frequencies, which
    % reads the curves, not the channel ranges the solver had.
    fe = plan.current_freq_mhz; fe(moved) = fin(moved); fe(rel) = NaN;
    a = m.atc & ~rel;
    writetable(plan, fullfile(run_dir, "plan_" + run_id + ".csv"));    % saved before the check, which can stop
    Ve = check_atc_edges_rev1(app, table(plan.radar_id(a), plan.radar_type(a), fe(a), VariableNames=["radar_id", "radar_type", "final_freq_mhz"]), ...
        curves, c.atc_emission_band_mhz, c.atc_edge_att_db, plan.radar_id(m.core & kept));
    writetable(Ve, fullfile(run_dir, "atc_edges_" + run_id + ".csv"));
    plan.edge_lo_mhz = NaN(height(plan), 1); plan.edge_hi_mhz = NaN(height(plan), 1);
    plan.edge_lo_mhz(a) = Ve.edge_lo_mhz; plan.edge_hi_mhz(a) = Ve.edge_hi_mhz;
    n_outside = nnz(~Ve.inside);
    edge_text = sprintf("ATC emission band %g-%g MHz (fundamental to %g dB down): %d records checked, outside: %d (core records left in place)", ...
        c.atc_emission_band_mhz, c.atc_edge_att_db, height(Ve), n_outside);
    in_band = m.core & ~m.edge_only;
    n_edge = [nnz(m.edge_only), nnz(m.edge_only & kept)];
    edge_text = [edge_text; sprintf("%g-%g MHz: %d core records, %d left; ATC outside the emission band at the band edge only: %d, %d left", ...
        c.core_band_mhz, nnz(in_band), nnz(in_band & kept), n_edge)];
end
if ~isempty(c.todays_separation_pairs)
    edge_text = [edge_text; "pairs kept at today's separation: " + strjoin(join(c.todays_separation_pairs, "|", 2), "; ") + ...
        " (" + info.n_listed_rows + " rows lowered)"];
end
if ~isempty(pairs_out)
    edge_text = [edge_text; "listed pairs outside this run: " + strjoin(join(pairs_out, "|", 2), "; ")];
end
% Independent check: the switch order replayed with every row, released
% records dropped (they bind nothing).
on = ~rel;
chk = table(plan.radar_id(on), moved(on), plan.current_freq_mhz(on), plan.switch_seq(on), plan.radar_group(on), ...
    VariableNames=["radar_id", "moving", "current_freq_mhz", "switch_seq", "radar_group"]);
if mode_final == "any"
    chk.switch_seq(chk.moving) = plan.step(on & moved);    % steps in order, any order inside a step
end
chk.switch_seq(~chk.moving) = NaN;
Eon = E(ismember(E.tx, chk.radar_id) & ismember(E.rx, chk.radar_id), :);
C = check_plan_switch_order_rev1(app, chk, Eon, fin(on));
Xs = plan_exempt_pairs_rev1(app, C.rows);
if height(M) > 0
    pc = table(plan.radar_id, plan.current_freq_mhz, fin, double(moved), double(rel), plan.switch_seq, ...
        VariableNames=["radar_id", "current_freq_mhz", "new_freq_mhz", "moved", "released", "switch_seq"]);
    if mode_final == "any"
        pc.switch_seq = plan.step;    % steps in order, any order inside a step
    end
    M = check_margin_pairs_rev1(app, pc, M);
    [~, ia] = ismember(M.a, pc.radar_id); [~, ib] = ismember(M.b, pc.radar_id);
    both_stay = pc.moved(ia) == 0 & pc.moved(ib) == 0;
    writetable(M, fullfile(run_dir, "margin_" + run_id + ".csv"));
end
writetable(plan, fullfile(run_dir, "plan_" + run_id + ".csv"));    % saved before the waves, which can stop (red team RT-06)
if height(c.limits) > 0
    % Independent check of the limits on the final frequencies.
    pf = plan.current_freq_mhz; pf(moved) = fin(moved); pf(rel) = NaN;
    V = check_plan_limits_rev1(app, table(string(plan.radar_id), pf, VariableNames=["radar_id", "final_freq_mhz"]), c.limits);
    writetable(V, fullfile(run_dir, "limit_violations_" + run_id + ".csv"));
    if height(V) > 0
        error("retune:cpsatStep3", "%d records end on a forbidden channel (limit_violations_%s.csv).", height(V), run_id);
    end
end
% Switch waves (Nick, December 17, 2026): the switch order as waves of
% radars that retune in any order; the margin's met rows bind them too.
Pw = plan;
if ismember("agency", string(gmf.Properties.VariableNames))
    [okg, kg] = ismember(string(Pw.radar_id), string(gmf.gmf_serial));
    Pw.agency = strings(height(Pw), 1);
    Pw.agency(okg) = string(gmf.agency(kg(okg)));
end
Mw = table();
if height(M) > 0
    Mw = M(:, ["a", "b", "soft_mhz", "met"]);
end
[Wv, Sv, Rv] = switch_waves_rev1(app, Pw, E, margin=Mw, phase_order=c.switch_waves_phase_order);
Cw = check_switch_waves_rev1(app, Pw, E, Wv, margin=Mw, phase_order=c.switch_waves_phase_order);
plan.switch_wave = Wv.switch_wave;
plan.switch_cluster = Wv.switch_cluster;
writetable(Rv, fullfile(run_dir, "switch_rules_" + run_id + ".csv"));
fam = string(plan.family);
wv_t = table((1:Sv.waves)', Sv.wave_sizes(:), VariableNames=["wave", "radars"]);
for f = unique(fam(~ismissing(fam)))'
    wv_t.(matlab.lang.makeValidName("records_" + lower(f))) = arrayfun(@(w) nnz(plan.switch_wave == w & fam == f), wv_t.wave);
end
writetable(wv_t, fullfile(run_dir, "waves_" + run_id + ".csv"));
writetable(plan, fullfile(run_dir, "plan_" + run_id + ".csv"));
unsolved = cpsat_unsolved_levels_rev1(app, Rb, soft_f, Sb.levels);
if nc
    unsolved = [("stage A " + cpsat_unsolved_levels_rev1(app, Ra, soft_a, Sa.levels)); ("stage B " + unsolved)];
end
if ~isempty(Sc)
    unsolved = [unsolved; ("stage C " + cpsat_unsolved_levels_rev1(app, R, soft_c, Sc.levels))];
elseif waves_after && any(Rb.step > 0)
    unsolved = [unsolved; "stage C (switch waves)"];
end
% The run's status is the weakest of its solves; each solve is named beside
% it (red team 2026-12-31 RT-04). Before, it was the final solve's alone.
status_all = Sb.status; status_text = "";
if nc
    stage_name = ["A", "B", "C"];
    each = [Sa.status, Sb.status]; if ~isempty(Sc), each(end + 1) = Sc.status; end
    status_text = " (" + strjoin("stage " + stage_name(1:numel(each)) + " " + each, ", ") + ")";
    if any(each ~= "OPTIMAL"), status_all = each(find(each ~= "OPTIMAL", 1)); end
end
st = struct(status=Sb.status, goals_not_solved={cellstr(unsolved)}, stay_pairs_short=Xs.n, stay_worst_short_mhz=Xs.worst_mhz, objective=Sb.objective, bound=Sb.bound, objective2=Sb.objective2, bound2=Sb.bound2, ...
    cuts=S.cuts, seconds=toc(t0), mode=mode_final, baseline=c.baseline, levels=Sb.levels, ...
    neighbor=opts.neighbor_dir, neighbor_note=strjoin(nb_note, "; "), bounds_applied=bounds_used, ...
    atc_outside_band=n_outside, core_edge_total=n_edge(1), core_edge_left=n_edge(2), switch_waves=Sv, workers=n_workers, seed=seed, dtime=dtime, ...
    wall_capped=S.wall_capped || Sb.wall_capped || (~isempty(Sa) && Sa.wall_capped));
if nc
    st.stage_a = struct(status=Sa.status, objective=Sa.objective, bound=Sa.bound, objective2=Sa.objective2, ...
        bound2=Sa.bound2, levels=Sa.levels, mode=c.mode);
end
if ~isempty(Sc)
    st.stage_c = struct(status=Sc.status, levels=Sc.levels, mode=c.mode);
end
writelines(jsonencode(st), fullfile(run_dir, "cpsat_status_" + run_id + ".json"));
% Step files in the layout the summary and histogram read.
f1 = plan.current_freq_mhz;
f1(moved & plan.step == 1) = fin(moved & plan.step == 1);
mk = @(cur_f, new_f, s) table(plan.radar_id, double(m.mv & plan.step == s), cur_f, new_f, double(new_f ~= cur_f), ...
    double(rel), double(kept), plan.step, plan.switch_seq, ...
    VariableNames=["radar_id", "moving", "current_freq_mhz", "new_freq_mhz", "moved", "released", "kept", "step", "switch_seq"]);
writetable(mk(plan.current_freq_mhz, f1, 1), fullfile(run_dir, "plan_" + run_id + "_step1.csv"));
writetable(mk(f1, fin, 2), fullfile(run_dir, "plan_" + run_id + "_step2.csv"));
left = m.core & kept;
writetable(table(plan.radar_id(left), plan.step(left), ones(nnz(left), 1), strings(nnz(left), 1), zeros(nnz(left), 1), ...
    VariableNames=["radar_id", "step", "round", "core", "optional"]), fullfile(run_dir, "kept_" + run_id + ".csv"));
writetable(table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_id", "to_lo_mhz", "to_hi_mhz"]), ...
    fullfile(run_dir, "extra_step1_" + run_id + ".csv"));
nex_top = nnz(m.nex & fin > c.nexrad_soft_top_mhz);
guard = nnz(m.atc & fin >= c.core_band_mhz(2) & fin < c.avoid_below_mhz);
summary = ["run_id: " + run_id
    "engine: CP-SAT, mode " + c.mode + "; link budget: " + opts.lb_label
    sprintf("records: %d (%d moving, %d core); retired before the plan: %d; NEXRAD added in step 1: %d", ...
        height(P), nnz(m.mv), nnz(m.core), info.n_retired, info.n_nex_added)
    sprintf("separation %s; gmf_cap %s%s: %d rows lowered to today's separation between the two radars (edges: required_lb_mhz, radar_capped)", ...
        c.separation, c.gmf_cap, from_text(c), info.n_radar_capped)
    sprintf("status: %s%s in %.0f s, %d cycle cuts", status_all, status_text, toc(t0), S.cuts)
    solver_line(n_workers, seed, dtime, st.wall_capped)
    "goals not solved (out of time; they had no say in the plan): " + strjoin([unsolved; repmat("none", isempty(unsolved), 1)], "; ")
    sprintf("core cleared: %d of %d (moved or released); core left: %s", nnz(m.core & (moved | rel)), nnz(m.core), ...
        strjoin(plan.radar_id(left), ", "))
    sprintf("records moved: %d; released: %d; ATC in guard band: %d; NEXRAD above %g MHz: %d", ...
        nnz(moved & fin ~= plan.current_freq_mhz), nnz(rel), guard, c.nexrad_soft_top_mhz, nex_top)
    sprintf("separation check (the plan against the separations it was given, after any ceiling and cap at today's separation; not I/N): " + ...
        "all_pass %d, failing %d, smallest margin %g MHz", C.all_pass, C.n_fail, C.min_margin_mhz)
    Xs.text
    edge_text
    sprintf("switch waves (%s): %d (%s radars); any time: %d of %d radars; rules %d (%d across agencies); " + ...
        "forced pairs %d; clusters %d (largest %d); wave check: %d failing of %d pairs", ...
        string(ifelse_phase(c.switch_waves_phase_order)), Sv.waves, strjoin(string(Sv.wave_sizes), ", "), ...
        Sv.free_radars, Sv.radars_moving, Sv.rules, Sv.cross_agency_rules, Sv.forced_pairs, Sv.clusters, ...
        Sv.largest_cluster, Cw.n_fail, Cw.n_checked)];
if nc
    lim = nnz(m.nex & m.rmax > 0 & fin >= c.nc_clear_ref_mhz & fin - m.rmax < c.nc_clear_ref_mhz);
    prof = arrayfun(@(t) sprintf("%g: %d", t, nnz(m.atc & fin >= c.core_band_mhz(2) & fin < t & ~rel)), c.nc_guard_thresholds_mhz);
    summary = [summary
        "baseline: nexrad_clear_single_move (stage A mode " + c.mode + ", " + Sa.status + "; stage B mode " + c.nc_stage_b_mode + ", " + Sb.status + ")"
        "ATC below each threshold (from " + c.core_band_mhz(2) + " MHz): " + strjoin(prof, ", ")
        sprintf("NEXRAD: mean %.1f MHz, above %g MHz: %d, limiting the ATC band: %d", mean(fin(m.nex)), ...
            c.nc_keep_at_or_below_mhz, nnz(m.nex & fin > c.nc_keep_at_or_below_mhz), lim)];
end
if height(M) > 0
    summary = [summary
        sprintf("margin %g MHz (pairs at 0 MHz flagged by link budget case %s, rank %s): %d pairs (%d stage A, %d stage B); " + ...
            "met at the end %d, met at the end and during the switch %d; pairs whose records both stay: %d (%d met)", ...
            c.margin_mhz, c.margin_case, c.margin_rank, height(M), nnz(M.stage == "A"), nnz(M.stage == "B"), ...
            nnz(M.met_end), nnz(M.met), nnz(both_stay), nnz(both_stay & M.met))
        "margin met by pair type: " + strjoin(arrayfun(@(t) sprintf("%s %d of %d", t, nnz(M.met & M.pair_type == t), ...
            nnz(M.pair_type == t)), unique(M.pair_type, "sorted")'), ", ")];
end
if c.first_goal == "on"
    Sx = S; if nc, Sx = Sa; end
    t1 = "not solved";
    for e = Sx.levels(:)'
        if ~isempty(flex_lv) && e.level == flex_lv(1)
            t1 = sprintf("level %d %s %g", e.level, e.status, e.objective);
        end
    end
    summary = [summary
        "switch-first goal: " + t1 + "; " + first_note];
end
if c.flex_goals ~= "off"
    Sx = S; if nc, Sx = Sa; end
    if waves_after, flex_lv = [flex_lv, NaN]; end    % the waves are stage C's
    lv_txt = strings(0, 1);
    for e = Sx.levels(:)'
        if ismember(e.level, flex_lv(max(end - 1, 1):end))
            lv_txt(end + 1) = sprintf("level %d %s %g", e.level, e.status, e.objective); %#ok<AGROW> two levels
        end
    end
    if ~isempty(Sc)
        e = Sc.levels([Sc.levels.level] == lv_c.waves);
        if ~isempty(e) && isfinite(e.objective)
            lv_txt(end + 1) = sprintf("waves_last: stage C level %d %s %g, bound %g; stage B plan's waves %g", ...
                e.level, e.status, e.objective, e.bound, -Sc.held_last);
        else
            lv_txt(end + 1) = "waves_last: stage C found no better plan in time";
        end
    end
    summary = [summary
        "flexibility goals: " + c.flex_goals + " (" + strjoin(lv_txt, "; ") + ")"];
end
summary = [summary; c_note];
if opts.neighbor_dir ~= ""
    summary = [summary
        "neighbor " + opts.neighbor_dir + ": " + strjoin(nb_note, "; ") + "; bounds used on goals: " + ...
            strjoin(string(bounds_used(:)'), ", ")];
end
writelines(summary, fullfile(run_dir, "run_summary.txt"));
if C.n_fail > 0
    error("retune:cpsatStep3", "The plan check found %d failing rows (%s).", C.n_fail, run_dir);
end
if Cw.n_fail > 0
    error("retune:cpsatStep3", "The switch wave check found %d failing pairs (%s).", Cw.n_fail, run_dir);
end
end

function t = ifelse_phase(on)
% How the summary names the wave rule.
if on, t = "lower steps first"; else, t = "mixed"; end
end

function k = top_level(R)
% Highest goal level among the records' L<k>_ columns (2 when none: the
% second goal), so a new level goes after every other goal.
t = regexp(string(R.Properties.VariableNames), '^L(\d+)_', 'tokens', 'once');
t = t(~cellfun(@isempty, t));
k = 2;
if ~isempty(t)
    k = max(cellfun(@(x) str2double(x{1}), t));
end
end

function k = soft_a_level(T)
% The soft rows' goal level (0 for no soft rows).
k = 0;
if height(T) > 0
    k = max(T.level);
end
end

function nb = neighbor_files(d)
% The neighbor run's files (empty struct for no neighbor).
nb = struct([]);
if d == ""
    return
end
if ~isfolder(d)
    error("retune:cpsatStep3", "Neighbor run folder not found: %s", d);
end
[~, rid] = fileparts(d);
f = @(n) fullfile(d, n);
nb = struct(dir=d, rid=string(rid), edges=f("edges_" + rid + ".csv"), status=f("cpsat_status_" + rid + ".json"), ...
    stage_a=struct(records=f("records_" + rid + "_stage_a.csv"), plan=f("plan_" + rid + "_stage_a.csv"), ...
        inputs=f("inputs_" + rid + "_stage_a.json"), work=f(fullfile("work_stage_a", "status.json")), ...
        status=f("cpsat_status_" + rid + "_stage_a.json")), ...
    final=struct(records=f("records_" + rid + ".csv"), plan=f("plan_" + rid + ".csv"), ...
        inputs=f("inputs_" + rid + ".json"), work=f(fullfile("work", "status.json")), ...
        status=f("cpsat_status_" + rid + ".json")));
end

function [R, bnd, note] = use_neighbor(nb, stage, R, rfile, E, mode_x, n_soft, solver)
% Hints from the neighbor's plan for this stage; bounds or implied
% infeasibility when the problems are nested (cpsat_nesting_rev1).
bnd = table();
note = "no neighbor";
if isempty(nb)
    return
end
key = stage;
if stage == "final_hints_only", key = "final"; end
s = nb.(key);
note = "hints from the neighbor's plan";
if isfile(s.plan)
    P = readtable(s.plan, TextType="string", Delimiter=",");
    if ~ismember("hint_freq_mhz", string(R.Properties.VariableNames))
        R.hint_freq_mhz = NaN(height(R), 1);
    end
    [in, at] = ismember(string(R.record_id), string(P.radar_id));
    R.hint_freq_mhz(in) = double(P.new_freq_mhz(at(in)));
else
    note = "no neighbor plan for hints";
end
if stage == "final_hints_only"
    return
end
if ~isfile(s.records) || ~isfile(nb.edges) || ~isfile(s.inputs)
    note = note + "; not nested (the neighbor's problem files are missing)";
    return
end
in_y = jsondecode(fileread(s.inputs));
if ~isfield(in_y, "solver") || string(in_y.solver) ~= solver
    note = note + "; not nested (the neighbor's solver code differs)";
    return
end
if string(in_y.mode) ~= mode_x || in_y.n_soft > 0 || n_soft > 0
    note = note + "; not nested (mode or soft rows differ)";
    return
end
rd = @(f) readtable(f, setvartype(detectImportOptions(f, Delimiter=","), "string"));
Ey = readtable(nb.edges, TextType="string", Delimiter=",");
[ok, why] = cpsat_nesting_rev1(rd(rfile), E, rd(s.records), Ey);
if ~ok
    note = note + "; not nested (" + why + ")";
    return
end
if ~isfile(s.status)
    if isfile(s.work) && ~isfile(s.plan)
        w = jsondecode(fileread(s.work));
        if isfield(w, "status") && string(w.status) == "INFEASIBLE"
            % record it for the next tighter run (red team RT-06)
            if key == "stage_a", wd = fullfile(fileparts(rfile), "work_stage_a"); else, wd = fullfile(fileparts(rfile), "work"); end
            if ~isfolder(wd), mkdir(wd); end
            writelines(jsonencode(struct(status="INFEASIBLE", implied_by=nb.dir)), fullfile(wd, "status.json"));
            error("retune:cpsatImpliedInfeasible", "Nested in %s, whose problem has no plan (INFEASIBLE): no plan here either.", nb.dir);
        end
    end
    note = note + "; nested, but the neighbor has no finished plan to bound this one";
    return
end
J = jsondecode(fileread(s.status));
if ~isfield(J, "bound")
    note = note + "; nested, but the neighbor's status has no bounds";
    return
end
g = 1; up = J.bound; ref = J.objective;
if isfield(J, "objective2") && ~isempty(J.objective2) && isfinite(J.objective2)
    g(end + 1) = 2; up(end + 1) = J.bound2; ref(end + 1) = J.objective2;
end
if isfield(J, "levels") && ~isempty(J.levels)
    L = J.levels;
    for q = 1:numel(L)
        e = L(q); if iscell(L), e = L{q}; end
        if ~ismember(string(e.status), ["OPTIMAL", "FEASIBLE"]) || isempty(e.bound), break, end
        g(end + 1) = e.level; up(end + 1) = e.bound; ref(end + 1) = e.objective; %#ok<AGROW> few levels
    end
end
bnd = table(g(:), up(:), ref(:), VariableNames=["goal", "upper", "ref"]);
note = note + "; nested: bounds from the neighbor on goals " + strjoin(string(g), ", ");
end

function n = met_by_group(app, P, plan, R, mode_x, M, nexrad_family)
% Margin pairs a solve's plan meets, by pair_group (0, 1, 2), with
% check_margin_pairs_rev1 (not the solver's own count).
pc = table(P.radar_id, P.current_freq_mhz, plan.new_freq_mhz, double(plan.moved == 1), double(plan.released == 1), plan.switch_seq, ...
    VariableNames=["radar_id", "current_freq_mhz", "new_freq_mhz", "moved", "released", "switch_seq"]);
if mode_x == "any", pc.switch_seq = R.step; end
C = check_margin_pairs_rev1(app, pc, M);
n = accumarray(pair_group(M, nexrad_family) + 1, double(C.met), [3 1])';
end

function g = pair_group(M, nexrad_family)
% 0 for two ATC records, 1 for two NEXRAD records, 2 for unlike records.
g = 2 * ones(height(M), 1);
g(M.stage == "A") = 0;
g(M.pair_type == nexrad_family + "-" + nexrad_family) = 1;
end

function [R, lv, note] = add_flex_levels(R, gmf, on, k0, c, first, P, cross_only)
% Optional switch-first goal (level k0 when first_goal is on): earns each
% group's weight when every record of the group clears and none waits for
% another radar. Then fewest switch rules across agencies, then fewest
% switch waves (when flex_goals is on; not with cross_only), weighted on the records whose new
% frequency this solve sets (on). The agency is each record's xg_group.
% A group record outside this solve must be one drop-first releases or one
% merged into a kept record (P.released_serials, P.radar_serials): the
% level counts it as cleared (red team 2026-12-22 RT-04).
lv = zeros(1, 0);
note = "";
if c.first_goal == "on"
    ids = string(R.record_id);
    keep = ismember(first.record_id, ids);
    tok = @(v) unique(strtrim(split(strjoin(v(v ~= ""), ";"), ";")));
    ok_out = [tok(string(P.released_serials)); tok(string(P.radar_serials))];
    bad = first.record_id(~keep & ~ismember(first.record_id, ok_out));
    if ~isempty(bad)
        error("retune:cpsatStep3", "first_groups_file records neither in the solve nor released: %s", ...
            strjoin(unique(bad), ", "));
    end
    n_g = numel(unique(first.group(keep)));
    note = sprintf("%d group%s, %d record%s left out (released, not in this solve)", n_g, plural(n_g), ...
        nnz(~keep), plural(nnz(~keep)));
    F = first(keep & first.weight > 0, :);
    cg = "L" + k0 + "_first_groups"; cw = "L" + k0 + "_w_first";
    R.(cg) = strings(height(R), 1); R.(cw) = strings(height(R), 1);
    if height(F) > 0
        % one ";" list per record: findgroups and splitapply (built-ins
        % considered: groupsummary takes numeric functions only)
        [gi, rid] = findgroups(F.record_id);
        [~, j] = ismember(rid, ids);
        R.(cg)(j) = splitapply(@(g) strjoin(g, ";"), F.group, gi);
        R.(cw)(j) = splitapply(@(w) strjoin(compose("%d", w), ";"), F.weight, gi);
    end
    lv = k0;
    k0 = k0 + 1;
end
if c.flex_goals == "off"
    return
end
if ~ismember("agency", string(gmf.Properties.VariableNames))
    error("retune:cpsatSettings", "flex_goals needs an agency column in the cleaned GMF.");
end
[ok, k] = ismember(string(R.record_id), string(gmf.gmf_serial));
R.xg_group = strings(height(R), 1);
R.xg_group(ok) = string(gmf.agency(k(ok)));
lv = [lv, k0];
c1 = "L" + k0 + "_w_cross";
R.(c1) = strings(height(R), 1); R.(c1)(on) = "1";
if cross_only
    return
end
lv(end + 1) = k0 + 1;
c2 = "L" + (k0 + 1) + "_w_waves";
R.(c2) = strings(height(R), 1); R.(c2)(on) = "1";
end

function s = plural(n)
% "s" unless n is 1.
s = "s";
if n == 1
    s = "";
end
end

function t = solver_line(n_workers, seed, dtime, wall_capped)
% Summary line naming the solver workers, seed and work limit.
w = sprintf("%d worker", n_workers);
if n_workers ~= 1
    w = w + "s";
end
if seed >= 0
    t = sprintf("solver: %s, seed %d", w, seed);
else
    t = sprintf("solver: %s, no seed", w);
end
if dtime > 0
    t = t + sprintf(", work limit %g per level", dtime);
    if wall_capped
        t = t + " (a level stopped at the wall cap: the plan may not repeat)";
    end
end
end

function t = from_text(c)
% " on rows from X MHz" when the GMF cap applies only from a threshold.
t = "";
if isfield(c, "gmf_cap_from_mhz") && isfinite(c.gmf_cap_from_mhz)
    t = sprintf(" on rows from %g MHz", c.gmf_cap_from_mhz);
end
end
