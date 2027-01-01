function summary_file = retune_scenarios_rev1(app, opts)
%retune_scenarios_rev1  Solve every scenario of a scenarios sheet with the CP-SAT step 3.
%
%   summary_file = retune_scenarios_rev1(app, Name=Value) runs one CP-SAT
%   step 3 (retune_step3_cpsat_rev1) per row of the scenarios sheet and
%   writes one summary row per scenario. A scenario is the baseline CP-SAT
%   settings with some rows changed, on the baseline link budget or one of
%   the link budget cases (stage 2g), with an optional ceiling of its own
%   or a margin added to every separation.
%
%   Scenarios sheet (scenarios_file), one row per scenario, every value as
%   text:
%     scenario     unique name (letters, digits, "_" and "-"); the folder
%                  name under out_root
%     group, label, source  free text (copied to the summary)
%     lb_case      blank for the baseline link budget, or a case_id of
%                  case_files
%     ceiling_mhz  blank, or the scenario's own separation ceiling
%                  (scenario_link_budget_rev1)
%     add_mhz      blank, or MHz added to every separation above 0 MHz
%     looser       blank, or the name of another scenario in the sheet:
%                  it runs first, and this scenario starts from its plans
%                  (solver hints) and, when nested in it, uses its proven
%                  bounds or its infeasibility (retune_step3_cpsat_rev1,
%                  neighbor_dir). Name the scenario this one tightens (a
%                  lower ceiling for a higher one, a higher NEXRAD top edge
%                  for a lower one) or any scenario to start from.
%     any other column: a CP-SAT setting (read_cpsat_settings_rev1) that
%                  the scenario sets; a blank cell keeps the baseline value
%   Every scenario's settings are read and checked before the first solve.
%
%   Name-value arguments:
%     scenarios_file, cpsat_file (baseline CP-SAT settings), lb_file
%     (baseline link budget), case_files (table case_id, lb_file,
%     eval_file, and optionally purpose: a "screen" case can't be a
%     scenario's lb_case; may be empty), margin_eval_file (the baseline margin
%     list, "" for none), gmf_file, states, settings_file (GA settings),
%     step1_phase, step2_phase, out_root, ids (only these scenarios;
%     empty: all), lb_label, config_dir (link budget configuration: each
%     plan's I/N is checked at its own frequencies,
%     retune_plan_interference_rev1; "" skips it), histogram_split ("" or
%     "label=type|type": ATC types drawn as their own group).
%
%   Every solved or kept scenario gets its standard histogram beside its
%   plan (plan_histogram_<run>.png; retune_run_histogram_rev1).
%
%   Scenarios run with each looser neighbor first (the sheet order
%   otherwise). A scenario whose folder holds done.txt with the same inputs
%   hash is kept. A scenario with no plan is a result (scenario_status_rev1:
%   infeasible, infeasible implied by its looser neighbor, or no plan in
%   the time limit). A scenario that stops with any other error is recorded
%   in the summary and the others still run; after the summary is written
%   the function stops with retune:scenarios naming them.
%
%   Output: out_root/scenarios_summary.csv (scenario, group, label,
%   lb_case, status, core_cleared, core_total, core_left, records_moved,
%   nexrad_mean_mhz, nexrad_max_mhz, nexrad_above (NEXRAD above
%   nexrad_top_mhz: nc_keep_at_or_below_mhz, else nexrad_soft_top_mhz),
%   switch waves (waves, wave_sizes, free_radars, switch_rules,
%   cross_agency_rules, forced_pairs, clusters, largest_cluster; from the
%   run's status json),
%   check_failing (separations, not I/N), i_n_radars_above,
%   i_n_pairs_above, i_n_pairs_worse_than_today, i_n_max_excess_db (the
%   plan's I/N against the criterion; NaN without config_dir), margin_pairs, margin_met,
%   atc_outside_band (ATC left with the fundamental outside atc_emission_band_mhz; NaN without it), core_edge_total and
%   core_edge_left (the core records only over that band's edge, and those left),
%   cpsat_status (the weaker stage), goals_not_solved, stay_pairs_short
%   (plan_exempt_pairs_rev1), atc_below_<t>
%   (every ATC record ending below t, any left in the core band included)
%   for each guard band threshold of the first scenario, seconds,
%   run_dir, source).
%
%   Errors: retune:scenarios.
%
%   Built-ins: readtable, writetable, writelines, compose, file_sha256_rev1 (no
%   built-in hashes files), tic, toc.
arguments (Input)
    app
    opts.scenarios_file (1, 1) string
    opts.cpsat_file (1, 1) string
    opts.lb_file (1, 1) string
    opts.case_files table = table(strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), VariableNames=["case_id", "lb_file", "eval_file", "purpose"])
    opts.margin_eval_file (1, 1) string = ""
    opts.gmf_file (1, 1) string
    opts.states (1, :) string = string.empty
    opts.settings_file (1, 1) string
    opts.step1_phase (1, 1) string
    opts.step2_phase (1, 1) string
    opts.out_root (1, 1) string
    opts.ids (1, :) string = string.empty
    opts.lb_label (1, 1) string = ""
    opts.limits_file (1, 1) string = ""
    opts.first_groups_file (1, 1) string = ""
    opts.config_dir (1, 1) string = ""
    opts.histogram_split (1, 1) string = ""
end
arguments (Output)
    summary_file {mustBeText, mustBeNonempty, mustBeFile}    % the files this step wrote
end
if opts.histogram_split ~= "", split_histogram_group_rev1(app, opts.histogram_split); end    % stop now on a bad one, not after a solve
SC = read_text_table(opts.scenarios_file);
v = string(SC.Properties.VariableNames);
if ~ismember("scenario", v)
    error("retune:scenarios", "%s needs a scenario column.", opts.scenarios_file);
end
SC.scenario = strtrim(SC.scenario);
if any(SC.scenario == "") || numel(unique(SC.scenario)) ~= height(SC) || any(~matches(SC.scenario, regexpPattern("[-A-Za-z0-9_]+")))
    error("retune:scenarios", "Scenario names must be unique, not blank, and use letters, digits, ""_"" and ""-"".");
end
if ~isempty(opts.ids)
    miss = setdiff(opts.ids, SC.scenario);
    if ~isempty(miss)
        error("retune:scenarios", "Scenarios not in the sheet: %s", strjoin(miss, ", "));
    end
end
reserved = ["scenario", "group", "label", "source", "lb_case", "ceiling_mhz", "add_mhz", "looser"];
for f = reserved(2:end)
    if ~ismember(f, v), SC.(f) = strings(height(SC), 1); end
end
SC.looser = strtrim(fillmissing(SC.looser, "constant", ""));
if ~isempty(opts.ids)
    % A looser neighbor left out by ids: its nearest chosen ancestor instead.
    keep = ismember(SC.scenario, opts.ids);
    for k = find(keep)'
        lz = SC.looser(k);
        seen = strings(0, 1);
        while lz ~= "" && any(SC.scenario == lz) && ~keep(SC.scenario == lz)
            if ismember(lz, seen)
                error("retune:scenarios", "The looser neighbors form a cycle: %s", strjoin([seen(:); lz], ", "));
            end
            seen(end + 1) = lz; %#ok<AGROW> short chain
            lz = SC.looser(SC.scenario == lz);
        end    % a name not in the sheet stays; order_by_looser_rev1 reports it
        SC.looser(k) = lz;
    end
    SC = SC(keep, :);
end
SC = order_by_looser_rev1(app, SC);
base = read_text_table(opts.cpsat_file);
base.setting = strtrim(base.setting);
known = [base.setting; cpsat_optional_settings_rev1(app)];
over = setdiff(v, reserved, "stable");
bad = setdiff(over, known);
if ~isempty(bad)
    error("retune:scenarios", "Scenario columns that are neither scenario fields nor CP-SAT settings: %s", strjoin(bad, ", "));
end
if ~isfolder(opts.out_root), mkdir(opts.out_root); end

% Check every scenario before the first solve.
n = height(SC);
job = repmat(struct(id="", settings_file="", lb_file="", eval_file="", adj=struct([]), hash="", c=struct()), n, 1);
for k = 1:n
    s = SC(k, :);
    id = s.scenario;
    d = fullfile(opts.out_root, id);
    if ~isfolder(d), mkdir(d); end
    T = base(:, ["setting", "value"]);
    for f = over
        val = strtrim(s.(f));
        if ismissing(val) || val == "", continue, end
        r = T.setting == f;
        if any(r)
            T.value(r) = val;
        else
            T = [T; table(f, val, VariableNames=["setting", "value"])]; %#ok<AGROW> a few rows
        end
    end
    sf = fullfile(d, "cpsat_settings_" + id + ".csv");
    writetable(T, sf);
    try
        c = read_cpsat_settings_rev1(app, sf);
    catch e
        error("retune:scenarios", "Scenario %s: %s", id, e.message);
    end
    lbf = opts.lb_file;
    lc = strtrim(s.lb_case);
    if ~ismissing(lc) && lc ~= ""
        j = find(opts.case_files.case_id == lc);
        if ~isscalar(j)
            error("retune:scenarios", "Scenario %s: link budget case %s isn't in the case list once.", id, lc);
        end
        if ~ismember("purpose", string(opts.case_files.Properties.VariableNames))
            error("retune:scenarios", "Scenario %s: the case list needs a purpose column (criterion or screen).", id);
        end
        if opts.case_files.purpose(j) == "screen"
            error("retune:scenarios", "Scenario %s: case %s is a screen case (margin pairs only); it can't be planned against.", id, lc);
        end
        lbf = opts.case_files.lb_file(j);
    end
    if ~isfile(lbf)
        error("retune:scenarios", "Scenario %s: no link budget file %s.", id, lbf);
    end
    ef = "";
    if c.margin_mhz > 0
        j = find(opts.case_files.case_id == c.margin_case);
        if isscalar(j)
            ef = opts.case_files.eval_file(j);
        elseif opts.margin_eval_file ~= ""
            ef = opts.margin_eval_file;
        else
            error("retune:scenarios", "Scenario %s: margin case %s has no link budget list.", id, c.margin_case);
        end
    end
    adj = struct([]);
    cm = str2double(s.ceiling_mhz); am = str2double(s.add_mhz);
    if isfinite(cm) || (isfinite(am) && am > 0)
        if ~isfinite(am), am = 0; end
        adj = struct(ceiling_mhz=cm, add_mhz=am, no_working_mhz=c.no_working_separation_mhz);
        if isfinite(cm) && cm <= 0
            error("retune:scenarios", "Scenario %s: ceiling_mhz must be above 0.", id);
        end
    end
    files = [sf; lbf; opts.gmf_file; opts.settings_file];
    if ef ~= "", files(end + 1) = ef; end %#ok<AGROW>
    if c.channel_limits == "on"
        if opts.limits_file == "" || ~isfile(opts.limits_file)
            error("retune:scenarios", "Scenario %s: channel_limits is on but there is no channel_limits sheet.", id);
        end
        files(end + 1) = opts.limits_file; %#ok<AGROW> one optional file
    end
    if c.first_goal == "on"
        if opts.first_groups_file == "" || ~isfile(opts.first_groups_file)
            error("retune:scenarios", "Scenario %s: first_goal is on but there is no first_groups_file.", id);
        end
        files(end + 1) = opts.first_groups_file; %#ok<AGROW> one optional file
    end
    if all(isfinite(c.atc_emission_band_mhz))
        cf = fullfile(opts.config_dir, "tx_emission_masks_rev1.csv");
        if opts.config_dir == "" || ~isfile(cf)
            error("retune:scenarios", "Scenario %s: atc_emission_band_mhz needs config_dir with tx_emission_masks_rev1.csv.", id);
        end
        files(end + 1) = cf; %#ok<AGROW> one optional file
    end
    h = strjoin([file_sha256_rev1(app, files, normalize_eol=true); compose("%.15g", cm); compose("%.15g", am); ...
        strjoin(opts.states, ","); opts.step1_phase; opts.step2_phase; "looser=" + s.looser], "|");    % hints can change ties
    job(k) = struct(id=id, settings_file=sf, lb_file=lbf, eval_file=ef, adj=adj, hash=h, c=c);
end

% Solve.
thr = guard_thresholds(job(1).c);
rows = cell(n, 1);
failed = strings(0, 1);
curves = table();
dirs = strings(n, 1);    % each scenario's run folder, for the scenarios that name it as looser
for k = 1:n
    j = job(k);
    d = fullfile(opts.out_root, j.id);
    done = fullfile(d, "done.txt");
    t0 = tic;
    run_dir = "";
    status = "ok";
    lz = SC.looser(k);
    nbr = "";
    if lz ~= ""
        nbr = dirs(SC.scenario == lz);
    end
    if isfile(done)
        L = readlines(done, EmptyLineRule="skip");
        if numel(L) >= 2 && L(1) == j.hash && isfolder(L(2))
            run_dir = L(2);
            status = "ok (kept)";
            if numel(L) >= 3
                status = L(3) + " (kept)";
            end
        end
    end
    if run_dir == ""
        say(app, "Scenario " + k + " of " + n + ": " + j.id);
        try
            run_dir = retune_step3_cpsat_rev1(app, lb_file=j.lb_file, gmf_file=opts.gmf_file, states=opts.states, ...
                settings_file=opts.settings_file, cpsat_file=j.settings_file, step1_phase=opts.step1_phase, ...
                step2_phase=opts.step2_phase, out_root=d, label="_" + j.id, lb_label=opts.lb_label, ...
                margin_eval_file=j.eval_file, lb_adjust=j.adj, neighbor_dir=nbr, limits_file=opts.limits_file, first_groups_file=opts.first_groups_file, ...
                config_dir=opts.config_dir);
            writelines([j.hash; run_dir], done);
        catch e
            [status, bad] = scenario_status_rev1(e, lz);
            say(app, "Scenario " + j.id + ": " + status);
            d2 = dir(fullfile(d, "*_cpsat_*"));
            if ~isempty(d2)
                [~, q] = max([d2.datenum]);
                run_dir = fullfile(d, d2(q).name);
            end
            if bad
                failed(end + 1) = j.id; %#ok<AGROW>
            elseif run_dir ~= ""
                writelines([j.hash; run_dir; status], done);    % a result: kept on the next run
            end
        end
    end
    dirs(k) = run_dir;
    if opts.config_dir ~= "" && startsWith(status, "ok")
        % I/N of the plan at its own frequencies (also for a kept scenario without it).
        [~, rid] = fileparts(run_dir);
        if ~isfile(fullfile(run_dir, "plan_interference_summary_" + rid + ".csv"))
            if isempty(curves)
                [~, curves] = fdr_type_pairs_rev1([], load_link_budget_config_rev1([], opts.config_dir));   % once per call
            end
            retune_plan_interference_rev1([], run_dir=run_dir, eval_csv=replace(j.lb_file, ".csv", "_evaluated.csv"), ...
                gmf_file=opts.gmf_file, curves=curves);
        end
    end
    if startsWith(status, "ok")
        png = retune_run_histogram_rev1(app, run_dir=run_dir, cpsat=j.c, name=j.id, split=opts.histogram_split);
        say(app, "Scenario " + j.id + ": histogram " + png);
    end
    rows{k} = summary_row(SC(k, :), j, status, run_dir, thr, toc(t0));
end
S = vertcat(rows{:});
summary_file = fullfile(opts.out_root, "scenarios_summary.csv");
writetable(S, summary_file);
say(app, "Scenarios: " + (n - numel(failed)) + " solved or kept, " + numel(failed) + " stopped; summary " + summary_file);
if ~isempty(failed)
    error("retune:scenarios", "%d scenarios stopped (summary %s): %s", numel(failed), summary_file, strjoin(failed, ", "));
end
end

function r = summary_row(s, j, status, run_dir, thr, sec)
% One summary row from the scenario's plan (its own count, not the solver's).
c = j.c;
top = c.nexrad_soft_top_mhz;
if isfield(c, "nc_keep_at_or_below_mhz"), top = c.nc_keep_at_or_below_mhz; end
r = table(s.scenario, s.group, s.label, s.lb_case, status, VariableNames=["scenario", "group", "label", "lb_case", "status"]);
vals = struct(core_cleared=NaN, core_total=NaN, core_left="", records_moved=NaN, nexrad_mean_mhz=NaN, ...
    nexrad_max_mhz=NaN, nexrad_above=NaN, check_failing=NaN, margin_pairs=NaN, margin_met=NaN, atc_outside_band=NaN, core_edge_total=NaN, core_edge_left=NaN, cpsat_status="", goals_not_solved="", stay_pairs_short=NaN, ...
    looser=s.looser, neighbor_note="", bounds_applied=NaN, waves=NaN, wave_sizes="", free_radars=NaN, ...
    switch_rules=NaN, cross_agency_rules=NaN, forced_pairs=NaN, clusters=NaN, largest_cluster=NaN, ...
    i_n_radars_above=NaN, i_n_pairs_above=NaN, i_n_pairs_worse_than_today=NaN, i_n_max_excess_db=NaN);
atc_below = NaN(1, numel(thr));
if run_dir ~= ""
    [~, rid] = fileparts(run_dir);
    pf = fullfile(run_dir, "plan_" + rid + ".csv");
    if isfile(pf)
        P = readtable(pf, TextType="string", Delimiter=",");
        core = P.core == 1; rel = P.released == 1;
        mv = P.new_freq_mhz ~= P.current_freq_mhz & ~rel;
        fin = P.current_freq_mhz; fin(mv) = P.new_freq_mhz(mv);
        left = core & ~mv & ~rel;
        atc = P.family == c.atc_family & ~rel; nex = P.family == c.nexrad_family;
        vals.core_cleared = nnz(core & ~left); vals.core_total = nnz(core);
        vals.core_left = strjoin(P.radar_id(left), "; ");
        vals.records_moved = nnz(mv);
        vals.nexrad_mean_mhz = mean(fin(nex)); vals.nexrad_max_mhz = max([fin(nex); NaN]);    % NaN with no NEXRAD in the run
        vals.nexrad_above = nnz(nex & fin > top);
        atc_below = arrayfun(@(t) nnz(atc & fin < t), thr);    % every ATC below the edge (red team RT-03)
    end
    tf = fullfile(run_dir, "run_summary.txt");
    if isfile(tf)
        L = readlines(tf);
        tk = regexp(L, "failing (\d+)", "tokens", "once");
        tk = tk(~cellfun(@isempty, tk));
        if ~isempty(tk), vals.check_failing = str2double(tk{end}{1}); end
        tk = regexp(L, "^status: (\S+)", "tokens", "once");
        tk = tk(~cellfun(@isempty, tk));
        if ~isempty(tk), vals.cpsat_status = string(tk{1}{1}); end
    end
    jf = fullfile(run_dir, "cpsat_status_" + rid + ".json");
    if isfile(jf)
        J = jsondecode(fileread(jf));
        if isfield(J, "stage_a") && string(J.stage_a.status) ~= "OPTIMAL" && vals.cpsat_status == "OPTIMAL"
            vals.cpsat_status = string(J.stage_a.status);    % the weaker of the two stages (red team 2026-12-25 F2)
        end
        if isfield(J, "stay_pairs_short"), vals.stay_pairs_short = J.stay_pairs_short; end
        if isfield(J, "goals_not_solved"), vals.goals_not_solved = strjoin(string(J.goals_not_solved(:)'), "; "); end
        if isfield(J, "atc_outside_band") && ~isempty(J.atc_outside_band), vals.atc_outside_band = J.atc_outside_band; end
        for e = ["core_edge_total", "core_edge_left"]
            if isfield(J, e) && ~isempty(J.(e)), vals.(e) = J.(e); end
        end
        if isfield(J, "neighbor_note"), vals.neighbor_note = string(J.neighbor_note); end
        if isfield(J, "bounds_applied"), vals.bounds_applied = numel(J.bounds_applied); end
        if isfield(J, "switch_waves")
            sw = J.switch_waves;
            vals.waves = sw.waves; vals.wave_sizes = strjoin(string(sw.wave_sizes(:)'), " ");
            vals.free_radars = sw.free_radars; vals.switch_rules = sw.rules;
            vals.cross_agency_rules = sw.cross_agency_rules; vals.forced_pairs = sw.forced_pairs;
            vals.clusters = sw.clusters; vals.largest_cluster = sw.largest_cluster;
        end
    end
    nf = fullfile(run_dir, "plan_interference_summary_" + rid + ".csv");
    if isfile(nf)
        I = readtable(nf, Delimiter=",");
        vals.i_n_radars_above = I.n_radars_above; vals.i_n_pairs_above = I.n_above;
        vals.i_n_pairs_worse_than_today = I.n_worse; vals.i_n_max_excess_db = I.max_excess_db;
    end
    mf = fullfile(run_dir, "margin_" + rid + ".csv");
    if isfile(mf)
        M = readtable(mf, TextType="string", Delimiter=",");
        vals.margin_pairs = height(M);
        vals.margin_met = nnz(double(M.met) == 1);
    end
end
for f = string(fieldnames(vals))'
    r.(f) = vals.(f);
end
r.nexrad_top_mhz = top;
for q = 1:numel(thr)
    r.("atc_below_" + thr(q)) = atc_below(q);
end
r.seconds = sec;
r.run_dir = string(run_dir);
r.source = s.source;
end

function t = guard_thresholds(c)
% The guard band thresholds the summary counts ATC below.
if isfield(c, "nc_guard_thresholds_mhz")
    t = c.nc_guard_thresholds_mhz;
else
    t = c.avoid_below_mhz;
end
end


function T = read_text_table(f)
% Every column as text, header on line 1.
if ~isfile(f)
    error("retune:scenarios", "File not found: %s", f);
end
io = detectImportOptions(f, Delimiter=",", VariableNamingRule="preserve");
io.VariableNamesLine = 1;
io.DataLines = [2 Inf];
io = setvartype(io, "string");
T = readtable(f, io);
for v = string(T.Properties.VariableNames)
    T.(v) = fillmissing(T.(v), "constant", "");
end
end

function say(app, msg)
retune_say_rev1(app, msg);
end
