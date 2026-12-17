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
%   Name-value arguments: lb_file, gmf_file, states (empty: all),
%   settings_file (GA settings), cpsat_file (CP-SAT settings), step1_phase,
%   step2_phase, out_root, label, lb_label.
%
%   Errors: retune:cpsatStep3 (the check finds a failing row).
%
%   Built-ins: readtable, writetable, jsonencode, datetime.
arguments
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
end
c = read_cpsat_settings_rev1(app, opts.cpsat_file);
gmf = readtable(opts.gmf_file, TextType="string", Delimiter=",");
if ~isempty(opts.states)
    gmf = gmf(ismember(gmf.state, opts.states), :);
end
lb = readtable(opts.lb_file, TextType="string", Delimiter=",");
lb = lb(ismember(string(lb.tx_gmf_serial), string(gmf.gmf_serial)) & ismember(string(lb.rx_gmf_serial), string(gmf.gmf_serial)), :);
ga = read_ga_settings_rev1(app, opts.settings_file);
if ~isempty(opts.lb_adjust)
    lb = scenario_link_budget_rev1(app, lb, opts.lb_adjust);    % a scenario's own ceiling or added margin
end
[P, E, info] = cpsat_problem_rev1(app, gmf, lb, ga, c, opts.step1_phase, opts.step2_phase);
[R, m] = cpsat_records_rev1(app, P, c);
% Best-effort margin pairs (setting margin_mhz above 0).
M = table();
if c.margin_mhz > 0
    if opts.margin_eval_file == ""
        error("retune:cpsatStep3", "margin_mhz is %g but no margin link budget list was given (case %s).", c.margin_mhz, c.margin_case);
    end
    M = cpsat_margin_rows_rev1(app, P, E, opts.margin_eval_file, c.margin_mhz, c.margin_w, c.nexrad_family);
end
soft_of = @(T, lv) addvars(T(:, ["a", "b", "soft_mhz", "w_soft"]), lv * ones(height(T), 1), NewVariableNames="level");
nc = c.baseline == "nexrad_clear_single_move";
tag = c.mode;
if nc, tag = "nc"; end
run_id = string(datetime("now", Format="yyyyMMdd_HHmm")) + "_cpsat_" + tag + opts.label;
run_dir = fullfile(opts.out_root, run_id);
if ~isfolder(run_dir), mkdir(run_dir); end
t0 = tic;
mode_final = c.mode;
rows = renamevars(E, ["tx", "rx"], ["a", "b"]);
Sa = [];
if nc
    [Ra, m] = cpsat_nc_stage_a_rev1(app, R, P, E, m, c);
    soft_a = table();
    if height(M) > 0
        soft_a = soft_of(M(M.stage == "A", :), top_level(Ra) + 1);
    end
    Sa = cpsat_assign_rev1(app, Ra, rows, mode=c.mode, seconds=c.seconds, ...
        max_rounds=c.max_rounds, workers=c.workers, work_folder=fullfile(run_dir, "work_stage_a"), soft_rows=soft_a);
    pa = P;
    pa.new_freq_mhz = Sa.plan.new_freq_mhz;
    pa.moved = Sa.plan.moved; pa.released = Sa.plan.released; pa.switch_seq = Sa.plan.switch_seq;
    writetable(pa, fullfile(run_dir, "plan_" + run_id + "_stage_a.csv"));
    writetable(Ra, fullfile(run_dir, "records_" + run_id + "_stage_a.csv"));
    R = cpsat_nc_stage_b_rev1(app, Ra, Sa.plan, m, c);
    mode_final = c.nc_stage_b_mode;
end
soft_f = table();
if height(M) > 0
    Mf = M;
    if nc
        Mf = M(M.stage == "B", :);
    end
    lv = top_level(R) + 1;
    if nc && c.margin_rank == "before_floor"
        % margin before pushing NEXRAD toward the floor: the floor level moves after it
        R = renamevars(R, ["L4_over_mhz", "L4_w_over"], ["L5_over_mhz", "L5_w_over"]);
        lv = 4;
    end
    soft_f = soft_of(Mf, lv);
end
S = cpsat_assign_rev1(app, R, rows, mode=mode_final, seconds=c.seconds, ...
    max_rounds=c.max_rounds, workers=c.workers, work_folder=fullfile(run_dir, "work"), soft_rows=soft_f);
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
writetable(plan, fullfile(run_dir, "plan_" + run_id + ".csv"));
writetable(E, fullfile(run_dir, "edges_" + run_id + ".csv"));
writetable(R, fullfile(run_dir, "records_" + run_id + ".csv"));
st = struct(status=S.status, objective=S.objective, bound=S.bound, cuts=S.cuts, seconds=toc(t0), mode=mode_final, ...
    baseline=c.baseline, levels=S.levels);
if nc
    st.stage_a = struct(status=Sa.status, objective=Sa.objective, levels=Sa.levels, mode=c.mode);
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
    sprintf("gmf_cap %s: %d rows lowered to today's separation between the two radars (edges: required_lb_mhz, radar_capped)", ...
        c.gmf_cap, info.n_radar_capped)
    sprintf("status: %s in %.0f s, %d cycle cuts", S.status, toc(t0), S.cuts)
    sprintf("core cleared: %d of %d (moved or released); core left: %s", nnz(m.core & (moved | rel)), nnz(m.core), ...
        strjoin(plan.radar_id(left), ", "))
    sprintf("records moved: %d; released: %d; ATC in guard band: %d; NEXRAD above %g MHz: %d", ...
        nnz(moved), nnz(rel), guard, c.nexrad_soft_top_mhz, nex_top)
    sprintf("check: all_pass %d, failing %d, smallest margin %g MHz", C.all_pass, C.n_fail, C.min_margin_mhz)];
if nc
    lim = nnz(m.nex & m.rmax > 0 & fin >= c.nc_clear_ref_mhz & fin - m.rmax < c.nc_clear_ref_mhz);
    prof = arrayfun(@(t) sprintf("%g: %d", t, nnz(m.atc & fin >= c.core_band_mhz(2) & fin < t & ~rel)), c.nc_guard_thresholds_mhz);
    summary = [summary
        "baseline: nexrad_clear_single_move (stage A mode " + c.mode + ", " + Sa.status + "; stage B mode " + mode_final + ", " + S.status + ")"
        "ATC below each threshold (from " + c.core_band_mhz(2) + " MHz): " + strjoin(prof, ", ")
        sprintf("NEXRAD: mean %.1f MHz, above %g MHz: %d, limiting the ATC band: %d", mean(fin(m.nex)), ...
            c.nc_keep_at_or_below_mhz, nnz(m.nex & fin > c.nc_keep_at_or_below_mhz), lim)];
end
if height(M) > 0
    summary = [summary
        sprintf("margin %g MHz (pairs at 0 MHz flagged by link budget case %s, rank %s): %d pairs (%d stage A, %d stage B); " + ...
            "met at the end %d, met at the end and during the switch %d; pairs whose records both stay: %d (%d met)", ...
            c.margin_mhz, c.margin_case, c.margin_rank, height(M), nnz(M.stage == "A"), nnz(M.stage == "B"), ...
            nnz(M.met_end), nnz(M.met), nnz(both_stay), nnz(both_stay & M.met))];
end
writelines(summary, fullfile(run_dir, "run_summary.txt"));
if C.n_fail > 0
    error("retune:cpsatStep3", "The plan check found %d failing rows (%s).", C.n_fail, run_dir);
end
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
