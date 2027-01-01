function run_dir = retune_step3_staged_rev1(app, opts)
%retune_step3_staged_rev1  Step 3: two moving steps solved together, with extra step-1 movers.
%
%   run_dir = retune_step3_staged_rev1(app, lb_file=..., gmf_file=...,
%   states=..., settings_file=..., step1_phase=..., step2_phase=...,
%   extra_step1=..., label=..., soft_eval_file=..., soft_mhz=...,
%   out_root=...) loads two phases from the GA settings
%   (load_ga_phase_inputs_rev1), adds the extra step-1 movers (table
%   radar_id, to_lo_mhz, to_hi_mhz; the whole radar moves), and solves both
%   steps at once (build_staged_problem_rev1, solve_exact_rev1; the GA,
%   ga_solve_rev1, runs when the exact search hits its limit).
%
%   Rules: within a step, radars switch in any order; step 1 finishes
%   before step 2, so a step-1 radar's old frequency doesn't bind step 2.
%   While there is no plan, optional separations among the conflicting
%   radars are dropped first, then the most constrained radar of the
%   smallest conflicting set stays where it is, and the search runs again.
%   When the exact search hits its limit and the GA fallback still leaves
%   conflicts, the movers at the conflicting ends (ga_conflict_pairs_rev1)
%   stay where they are and the search runs again (Nick, December 15,
%   2026), so a run finishes in MATLAB without anyone stepping in.
%
%   filter_max_nodes (default Inf, no change) caps each search of the
%   exact search's deletion filter (solve_exact_rev1). When a radar has no
%   channel left, the filter otherwise spends a full exact_max_nodes
%   search on the rest of the problem in every round, only to keep that
%   radar in the conflicting set. A smaller cap can change which set is
%   reported when a proof needs more assignments than the cap.
%
%   Optional separations (soft_eval_file, a link budget _evaluated CSV at a
%   stricter criterion; "" for none): pairs that need 0 MHz both ways in
%   lb_file but more than 0 MHz there get soft_mhz if the plan can give it.
%
%   Each step is then checked on its own with check_plan_delta_f_rev1.
%   Writes, in out_root/<run_id>/: plan_<run_id>_step1.csv and _step2.csv
%   (each with its _delta_f_check.csv; column stuck_regardless is 1 for a
%   record no plan can move: no candidate clears the fixed radars and the
%   current frequencies of movers in the same or a later step,
%   exempt_infeasible_movers_rev1 with step), kept_<run_id>.csv,
%   extra_step1_<run_id>.csv, ga_conflicts_<run_id>.csv (the pairs each GA
%   round couldn't clear), reinserted_<run_id>.csv (kept radars that fit
%   back in after the plan solved, reinsert_kept_rev1),
%   optional_<run_id>.csv, run_summary.txt.
%   lb_label and soft_label are how the summary names the two files.
%
%   Built-ins: readtable, ismember, unique.

arguments (Input)
    app
    opts.lb_file (1, 1) string
    opts.gmf_file (1, 1) string
    opts.states (1, :) string
    opts.states_tag (1, 1) string = ""   % name tag; "" for retune_states_tag_rev1(states)
    opts.settings_file (1, 1) string
    opts.step1_phase (1, 1) string
    opts.step2_phase (1, 1) string
    opts.extra_step1 table
    opts.label (1, 1) string
    opts.soft_eval_file (1, 1) string
    opts.soft_mhz (1, 1) double
    opts.out_root (1, 1) string
    opts.lb_label (1, 1) string = ""
    opts.soft_label (1, 1) string = ""
    opts.exact_max_nodes (1, 1) double {mustBePositive} = 1e7   % solve_exact_rev1 max_nodes (tests set it small)
    opts.filter_max_nodes (1, 1) double {mustBePositive} = Inf  % solve_exact_rev1 filter_max_nodes (Inf: same as exact_max_nodes)
end
arguments (Output)
    run_dir {mustBeText, mustBeNonempty, mustBeFolder}    % the run's folder
end

states = opts.states;
states_tag = opts.states_tag;
if states_tag == ""
    states_tag = retune_states_tag_rev1(states);
end
step1_phase = opts.step1_phase;
step2_phase = opts.step2_phase;
extra_step1 = opts.extra_step1;
label = opts.label;
soft_eval_file = opts.soft_eval_file;
soft_mhz = opts.soft_mhz;
if opts.lb_label == ""
    opts.lb_label = opts.lb_file;
end
if opts.soft_label == ""
    opts.soft_label = soft_eval_file;
end

gmf = read_fixed_header(opts.gmf_file);
gmf = gmf(ismember(string(gmf.state), states), :);
lb = read_fixed_header(opts.lb_file);
in_scope = ismember(string(lb.tx_gmf_serial), string(gmf.gmf_serial)) & ismember(string(lb.rx_gmf_serial), string(gmf.gmf_serial));
lb = lb(in_scope, :);
settings = read_ga_settings_rev1(app, opts.settings_file);
raster = str2double(settings.value(settings.setting == "raster_mhz"));
% GA fallback when the exact search hits its limit: "expand" (expanding-node
% GA, heaviest-component order, keep-stuck; Nick, December 15, 2026) or
% "min_conflicts" (ga_solve_rev1). Settings rows ga_fallback and, for
% "expand", expand_pop_size, expand_max_pop_size, expand_max_iter,
% expand_max_num_no_change.
ga_fallback = "expand";
if any(settings.setting == "ga_fallback")
    ga_fallback = settings.value(settings.setting == "ga_fallback");
end
if ~ismember(ga_fallback, ["expand", "min_conflicts"])
    error("retune:gaSettings", "ga_fallback must be ""expand"" or ""min_conflicts""; got %s.", ga_fallback);
end
expand_set = @(name) setting_number(settings, "expand_" + name);

[R1, edges] = load_ga_phase_inputs_rev1(app, gmf, lb, settings, step1_phase);
R2 = load_ga_phase_inputs_rev1(app, gmf, lb, settings, step2_phase);
ids = string(R1.radar_id);
if ~isequal(ids, string(R2.radar_id))
    error("retune:runInputs", "The two phases list different radar records.");
end
step = zeros(height(R1), 1);
step(R2.moving) = 2;
step(R1.moving) = 1;
radars = R2;
radars.moving = step > 0;
radars.candidates_mhz(step == 1) = R1.candidates_mhz(step == 1);
radars.optional = (step == 1 & R1.optional) | (step == 2 & R2.optional);   % optional movers give way first
for q = 1:height(extra_step1)    % a few extra radars; built-ins considered: ismember finds each one
    k = ids == string(extra_step1.radar_id(q));
    if ~any(k)
        error("retune:runInputs", "Extra mover %s isn't in the radar table.", extra_step1.radar_id(q));
    end
    g = radars.radar_group == radars.radar_group(k);
    radars.moving(g) = true;
    radars.optional(g) = false;      % a blocker moves to free a stuck radar: a core mover
    step(g) = 1;
    blk = (extra_step1.to_lo_mhz(q):raster:extra_step1.to_hi_mhz(q))';
    if settings.value(settings.setting == step1_phase + "_search_order") == "high_first"
        blk = flip(blk);    % blockers move in step 1: same order as the step 1 phase
    end
    radars.candidates_mhz(g) = {blk};
end

% Optional separations: pairs at 0 MHz both ways now, above 0 MHz at the
% stricter criterion (calculated value, before the cap at today's GMF
% separation, so pairs on one channel today still count).
soft = table(strings(0, 1), strings(0, 1), zeros(0, 1), VariableNames=["tx", "rx", "required_mhz"]);
if soft_eval_file ~= ""
    A = read_fixed_header(replace(opts.lb_file, ".csv", "_evaluated.csv"));
    B = read_fixed_header(soft_eval_file);
    [ok, i] = ismember([A.tx A.rx], [B.tx B.rx], "rows");
    if ~all(ok)
        error("retune:runInputs", "The stricter link budget doesn't list the same pairs.");
    end
    B = B(i, :);
    ta = string(A.tx_serial);
    ra = string(A.rx_serial);
    busy = unique([ta(A.delta_f_required_mhz > 0) + "|" + ra(A.delta_f_required_mhz > 0); ...
        ra(A.delta_f_required_mhz > 0) + "|" + ta(A.delta_f_required_mhz > 0)]);
    cand = (B.delta_f_calculated_mhz > 0 | isnan(B.delta_f_calculated_mhz)) & A.delta_f_required_mhz == 0 ...
        & ~ismember(ta + "|" + ra, busy) & ismember(ta, ids) & ismember(ra, ids);
    a = ta(cand);
    b = ra(cand);
    sw = a > b;                             % order each pair (min doesn't take strings)
    [a(sw), b(sw)] = deal(b(sw), a(sw));
    u = unique([a b], "rows");
    soft = table(u(:, 1), u(:, 2), soft_mhz * ones(size(u, 1), 1), VariableNames=soft.Properties.VariableNames);
end
n_soft = height(soft);
dropped_soft = soft([], :);
cand0 = radars.candidates_mhz;                  % candidates before any radar is kept (reinsert pass)
% Stuck regardless (Nick, December 15, 2026): records no plan can move,
% because no candidate clears the radars that can't change (fixed radars,
% and the current frequency of movers in the same or a later step).
[~, stuck_ex] = exempt_infeasible_movers_rev1(app, radars, edges, step=step);
stuck_ids = string(stuck_ex.radar_id);

tic
kept = table(strings(0, 1), zeros(0, 1), zeros(0, 1), strings(0, 1), false(0, 1), VariableNames=["radar_id", "step", "round", "core", "optional"]);
ga_conflicts = table(zeros(0, 1), zeros(0, 1), zeros(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), ...
    zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["round", "node_a", "node_b", "radar_a", "radar_b", ...
    "kind_a", "kind_b", "required_mhz", "f_a_mhz", "f_b_mhz", "separation_mhz"]);
for round_k = 1:200
    P = build_staged_problem_rev1(app, radars, [edges; soft], step);
    S = solve_exact_rev1(app, P, max_nodes=opts.exact_max_nodes, filter_max_nodes=opts.filter_max_nodes);
    if S.status == "limit" && ga_fallback == "expand"
        % Exact search hit its limit: expanding-node GA (Nick, December 15,
        % 2026: "Swap the pipeline fallback to the expanding node"), with
        % the heaviest-component order and keep-stuck, so it always ends with
        % a plan that clears every row. Its moves change only the radars at
        % the first conflict, each to its highest clear candidate.
        w = hard_cluster_weights_rev1(app, P, "heavy_component");
        G = ga_expand_rev1(app, P, weight="custom", node_weight=w, expand="induced", keep_stuck=true, ...
            pop_size=expand_set("pop_size"), max_pop_size=expand_set("max_pop_size"), ...
            max_iter=expand_set("max_iter"), max_num_no_change=expand_set("max_num_no_change"), seed=1);
        fprintf("Round %d: exact search hit its limit; expanding-node GA fallback: %s, %d kept, %d generations, seed %d\n", ...
            round_k, G.status, numel(G.kept_cols), G.generations, G.seed);
        if G.status == "solved"
            kc = G.kept_cols(:);
            if ~isempty(kc)
                kid = string(P.radar_ids(P.radar_of_node(P.moving_nodes(kc))));
                g = ismember(radars.radar_group, radars.radar_group(ismember(ids, kid))) & radars.moving;
                why = "GA keep-stuck: " + strjoin(G.bottlenecks.kept_radar_ids, "; ");
                kept = [kept; table(ids(g), step(g), repmat(round_k, nnz(g), 1), repmat(why, nnz(g), 1), radars.optional(g), ...
                    VariableNames=["radar_id", "step", "round", "core", "optional"])]; %#ok<AGROW> one round
                radars.moving(g) = false;
                radars.candidates_mhz(g) = num2cell(radars.current_freq_mhz(g));
                step(g) = 0;
            end
            S.plan_mhz = G.plan_mhz;       % kept columns sit on their current frequency
            S.status = "solved (expanding-node GA fallback)";
            break
        end
        % Not solved: a kept radar's current frequency can't clear another
        % radar's current frequency (today's pair). Fix the kept radars and
        % run again; with them fixed, today's pairs are pre-existing.
        kc = G.kept_cols(:);
        if isempty(kc)
            error("retune:exactSearch", "The expanding-node GA fallback ended without a plan and kept nothing (%s).", G.status);
        end
        kid = string(P.radar_ids(P.radar_of_node(P.moving_nodes(kc))));
        g = ismember(radars.radar_group, radars.radar_group(ismember(ids, kid))) & radars.moving;
        why = "GA keep-stuck: " + strjoin(G.bottlenecks.kept_radar_ids, "; ");
        kept = [kept; table(ids(g), step(g), repmat(round_k, nnz(g), 1), repmat(why, nnz(g), 1), radars.optional(g), ...
            VariableNames=["radar_id", "step", "round", "core", "optional"])]; %#ok<AGROW> a few rounds
        radars.moving(g) = false;
        radars.candidates_mhz(g) = num2cell(radars.current_freq_mhz(g));
        step(g) = 0;
        continue
    elseif S.status == "limit"
        % Exact search hit its limit: min-conflicts GA fallback (ga_fallback = min_conflicts).
        G = ga_solve_rev1(app, P);
        fprintf("Round %d: exact search hit its limit; GA fallback: %s, %d conflicts, %d generations, seed %d\n", ...
            round_k, G.status, G.n_conflicts, G.generations, G.seed);
        if G.status == "solved"
            S.plan_mhz = G.plan_mhz;
            S.status = "solved (GA fallback)";
            break
        end
        % The GA left conflicts: the movers at the conflicting ends stay on
        % their current frequencies, and the search runs again (Nick,
        % December 15, 2026: keep the radars of the conflicting pairs).
        [Cg, keep_ids] = ga_conflict_pairs_rev1(app, P, G.plan_index);
        % Optional separations among the conflicting radars go first, as on
        % the infeasible path (red team RT-05).
        conf_ids = unique([Cg.radar_a; Cg.radar_b]);
        in_conf = ismember(soft.tx, conf_ids) & ismember(soft.rx, conf_ids);
        if any(in_conf)
            dropped_soft = [dropped_soft; soft(in_conf, :)]; %#ok<AGROW> a few rounds
            soft = soft(~in_conf, :);
            continue
        end
        if isempty(keep_ids)
            error("retune:exactSearch", "The GA left %d conflicts but no mover to keep in place.", G.n_conflicts);
        end
        Cg = addvars(Cg, repmat(round_k, height(Cg), 1), Before=1, NewVariableNames="round");
        ga_conflicts = [ga_conflicts; Cg]; %#ok<AGROW> a few rounds
        keep_ids = prefer_optional_rev1(app, keep_ids, ids(radars.optional & radars.moving));   % optional movers give way first
        g = ismember(radars.radar_group, radars.radar_group(ismember(ids, keep_ids))) & radars.moving;
        pairs = strjoin(unique(Cg.radar_a + "-" + Cg.radar_b), ", ");
        kept = [kept; table(ids(g), step(g), repmat(round_k, nnz(g), 1), repmat("GA conflicts: " + pairs, nnz(g), 1), radars.optional(g), ...
            VariableNames=["radar_id", "step", "round", "core", "optional"])]; %#ok<AGROW> a few rounds
        fprintf("Round %d: %d conflicting pairs; %d moving records kept in place: %s\n", round_k, height(Cg), nnz(g), strjoin(ids(g), ", "));
        radars.moving(g) = false;
        radars.candidates_mhz(g) = num2cell(radars.current_freq_mhz(g));
        step(g) = 0;
        continue
    end
    if S.status ~= "infeasible"
        break
    end
    % Drop optional separations among the conflicting radars first.
    in_core = ismember(soft.tx, S.core_radar_ids) & ismember(soft.rx, S.core_radar_ids);
    if any(in_core)
        dropped_soft = [dropped_soft; soft(in_core, :)]; %#ok<AGROW> a few rounds
        soft = soft(~in_core, :);
        continue
    end
    cid = string(P.radar_ids(P.radar_of_node(P.moving_nodes)));
    ds = S.domain_size;
    ds(~ismember(cid, S.core_radar_ids)) = Inf;
    opt_core = ismember(cid, prefer_optional_rev1(app, S.core_radar_ids, ids(radars.optional & radars.moving)));
    ds(~opt_core) = Inf;                          % optional movers give way before core movers
    [~, pick] = min(ds);
    g = radars.radar_group == radars.radar_group(ids == cid(pick));
    kept = [kept; table(ids(g), step(g), repmat(round_k, nnz(g), 1), repmat(strjoin(S.core_radar_ids, ", "), nnz(g), 1), radars.optional(g), ...
        VariableNames=["radar_id", "step", "round", "core", "optional"])]; %#ok<AGROW> a few rounds
    radars.moving(g) = false;
    radars.candidates_mhz(g) = num2cell(radars.current_freq_mhz(g));
    step(g) = 0;
end
if ~startsWith(S.status, "solved")
    if round_k == 200
        error("retune:exactSearch", "Staged search used all 200 rounds without a plan (last status %s).", S.status);
    end
    error("retune:exactSearch", "Staged search ended with status %s.", S.status);
end
secs = toc;

% New frequency per record, then an independent check of each step.
new_f = radars.current_freq_mhz;
new_f(P.radar_of_node(P.moving_nodes)) = S.plan_mhz;
% Reinsert pass: each kept radar gets one more try with every other radar on
% its planned channel (red team RT-01; Nick, December 15, 2026).
[radars, step, new_f, reinserted] = reinsert_kept_rev1(app, radars, edges, step, new_f, cand0, kept);
if height(reinserted) > 0
    fprintf("Reinsert pass: %d kept records fit back in: %s\n", height(reinserted), strjoin(reinserted.radar_id, ", "));
end
reinserted.round = kept.round(match_rows(kept.radar_id, reinserted.radar_id));
kept = kept(~ismember(kept.radar_id, reinserted.radar_id), :);
run_id = string(datetime("now", Format="yyyyMMdd_HHmm")) + "_" + step1_phase + "_" + step2_phase + "_" + states_tag + "_staged" + label;
out_dir = fullfile(opts.out_root, run_id);
mkdir(out_dir);
r1 = radars;
r1.moving = step == 1;
f1 = r1.current_freq_mhz;
f1(step == 1) = new_f(step == 1);
c1 = check_plan_delta_f_rev1(app, r1, edges, f1);
r2 = radars;
r2.current_freq_mhz = f1;
r2.moving = step == 2;
c2 = check_plan_delta_f_rev1(app, r2, edges, new_f);
flag = @(c) table(c.radars.radar_id, ismember(string(c.radars.radar_id), stuck_ids), ...
    VariableNames=["radar_id", "stuck_regardless"]);
write_plan_csv_rev1(app, c1, fullfile(out_dir, "plan_" + run_id + "_step1.csv"), run_id=run_id, extra=flag(c1));
write_plan_csv_rev1(app, c2, fullfile(out_dir, "plan_" + run_id + "_step2.csv"), run_id=run_id, extra=flag(c2));
writetable(kept, fullfile(out_dir, "kept_" + run_id + ".csv"));
writetable(ga_conflicts, fullfile(out_dir, "ga_conflicts_" + run_id + ".csv"));
writetable(reinserted, fullfile(out_dir, "reinserted_" + run_id + ".csv"));
writetable(extra_step1, fullfile(out_dir, "extra_step1_" + run_id + ".csv"));
n_soft_unmet = 0;
if n_soft > 0
    allsoft = [soft; dropped_soft];
    [~, ia] = ismember(allsoft.tx, ids);
    [~, ib] = ismember(allsoft.rx, ids);
    allsoft.f_tx_mhz = new_f(ia);
    allsoft.f_rx_mhz = new_f(ib);
    allsoft.separation_mhz = abs(new_f(ia) - new_f(ib));
    allsoft.met = allsoft.separation_mhz >= allsoft.required_mhz;
    allsoft.dropped = [false(height(soft), 1); true(height(dropped_soft), 1)];
    n_soft_unmet = sum(~allsoft.met);
    writetable(allsoft, fullfile(out_dir, "optional_" + run_id + ".csv"));
end

summary = [
    "run_id: " + run_id
    "steps: " + step1_phase + " then " + step2_phase + "; states: " + strjoin(states, ", ") + "; link budget: " + opts.lb_label
    "extra step-1 movers: " + height(extra_step1) + " " + strjoin([string(extra_step1.radar_id) + " (" + extra_step1.to_lo_mhz + "-" + extra_step1.to_hi_mhz + " MHz)"; ""], ", ")
    "moving: step 1 " + nnz(step == 1) + " records, step 2 " + nnz(step == 2) + " records; kept in place: " + height(kept) + " records (" + nnz(kept.optional) + " optional movers) " + strjoin([kept.radar_id; ""], ", ")
    "reinsert pass: " + height(reinserted) + " kept records moved back in " + strjoin([reinserted.radar_id; ""], ", ")
    "optional " + soft_mhz + " MHz separations: " + n_soft + " pairs; kept in the search " + height(soft) + ", dropped " + height(dropped_soft) + ", not met in the plan " + n_soft_unmet + "; from " + opts.soft_label
    "GA fallback (if the exact search hits its limit): " + ga_fallback
    "exact search: " + S.status + " in " + round(secs, 1) + " s; GA conflicts kept in place: " + height(ga_conflicts) + " pairs over " + numel(unique(ga_conflicts.round)) + " rounds"
    "separation check step 1: all_pass " + c1.all_pass + ", failing " + c1.n_fail + ", smallest margin " + margin_text(c1.min_margin_mhz)
    "separation check step 2: all_pass " + c2.all_pass + ", failing " + c2.n_fail + ", smallest margin " + margin_text(c2.min_margin_mhz)
    ];
writelines(summary, fullfile(out_dir, "run_summary.txt"));
disp(summary)
run_dir = string(out_dir);

end

function k = match_rows(a, b)
% Row of a for each value of b (every b is in a).
[~, k] = ismember(string(b), string(a));
end

function t = margin_text(m)
% Smallest margin as text; a step with no movers has none (red team RT-03).
if isempty(m) || all(isnan(m))
    t = "none (no movers)";
else
    t = string(m) + " MHz";
end
end

function T = read_fixed_header(file)
opts = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve");
opts.VariableNamesLine = 1;
opts.DataLines = [2 Inf];
T = readtable(file, opts);
end

function v = setting_number(settings, name)
% A numeric GA setting; it must be in the settings file when it's used.
k = settings.setting == name;
if ~any(k)
    error("retune:gaSettings", "Setting %s is missing from the settings file.", name);
end
v = str2double(settings.value(k));
if ~isfinite(v)
    error("retune:gaSettings", "Setting %s isn't a number: %s.", name, settings.value(k));
end
end
