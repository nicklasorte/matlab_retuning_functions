function S = cpsat_assign_rev1(app, records, rows, opts)
%cpsat_assign_rev1  Exact frequency assignment with OR-Tools CP-SAT, called from MATLAB.
%
%   S = cpsat_assign_rev1(app, records, rows, Name=Value) writes the
%   problem to CSV files, runs python/cpsat_assign_rev1.py with the Python
%   that pyenv names (or opts.python), and reads the plan back. The solver
%   maximizes the weighted records that move and proves the optimum when
%   it finishes in time. It needs Python 3 with the ortools package
%   (pip install ortools); MATLAB itself needs no toolbox for this.
%
%   records  table, one row per record: record_id, group (records of one
%            radar move together), step (0 never moves; movers 1, 2, ...),
%            current_freq_mhz, cand_lo_mhz, cand_hi_mhz (integer channel
%            range, 1 MHz grid). Optional: w_move (weight when the record
%            moves, default 1 for movers), bonus_at_or_above_mhz and
%            w_bonus, penalty_below_mhz and w_penalty, hint_freq_mhz,
%            xg_group (text, for example the agency: the cross-rule
%            level's groups),
%            must_move (1: the record's radar must move; an optional
%            record also meets it by being released; default NaN or 0),
%            w_keep (above 0 makes the record optional: the solver may
%            release it, a released record binds nothing, each kept
%            optional record earns w_keep, and a released record earns its
%            w_move as if it moved; only a record with step above 0 may be
%            optional; default 0).
%            Second goal, to rank plans tied on the first (optional):
%            w2_stay, w2_freq, w2_below with thr2_below_mhz, w2_above with
%            thr2_at_or_above_mhz, w2_over with thr2_over_mhz (see the
%            Python file). The first goal is
%            solved, held at its best value, then the second is maximized.
%   rows     table: a, b (record_id), required_mhz (finite, at least 0).
%
%   Checks (retune:cpsat): unique record_id; finite current_freq_mhz;
%   integer step at least 0; for movers, integer cand_lo_mhz <=
%   cand_hi_mhz; one step for every mover of a group; finite required_mhz
%   at least 0. A record of a radar that never moves (step 0) binds the
%   radar's movers at its current frequency.
%
%   Rules and the switching modes are in the Python file's help:
%   mode "any" (every new frequency clears every other mover's current
%   frequency, except a lower step's for a higher step) or "sequenced"
%   (radars switch in a planned order, written as switch_seq), or "phased"
%   (steps switch in order, every step-1 radar before any step-2 radar;
%   inside a step the order is planned as in "sequenced"), or "ordered"
%   (the "sequenced" rule with the order in the model: an integer switch
%   position per radar, so one solve, no cycle cuts).
%
%   Name-value options: mode ("sequenced"), seconds (60), workers (2),
%   seed (-1: none; 0 or more fixes the search, so one worker repeats),
%   dtime (0: off; above 0 is a work-based limit per goal level in CP-SAT
%   deterministic time, and seconds is then only a wall cap: with one
%   worker and a seed, a level stopped by the work limit repeats; with
%   more workers the limit isn't exact and the plan doesn't repeat),
%   max_rounds (100, cycle cuts in sequenced mode), python ("" for
%   pyenv().Executable), script ("" for the file beside this repo's
%   src folder), work_folder ("" for a new temporary folder), soft_rows
%   (table a, b, soft_mhz, w_soft, level: best-effort pairs, see the
%   Python script; empty for none), bounds (table goal, upper, ref: goal
%   bounds from a looser problem that holds every plan of this one; pass
%   them only after cpsat_nesting_rev1 confirms the nesting, since a wrong
%   bound can cap a goal without an error; empty for none).
%   hold_plan (table record_id, moved, new_freq_mhz, released; empty for
%   none; mode "ordered"): a plan of this problem. Every goal but the last
%   level is held at that plan's value (level status HELD, bound NaN), and
%   only the last level is solved. steps_clear (false; mode "ordered"): a
%   lower step never waits for a higher one.
%   Extra goal levels: records columns named L<k>_below_mhz, L<k>_w_below,
%   L<k>_short_mhz, L<k>_w_short, L<k>_over_mhz, L<k>_w_over, L<k>_w_move
%   (numbers or ";"-separated lists) pass to the solver as they are.
%
%   S fields: plan (record_id, moved, new_freq_mhz, switch_seq, released), status
%   ("OPTIMAL" or "FEASIBLE": the weakest of the solves), status_first (the
%   first goal's solve), objective and bound (first goal), objective2 and
%   bound2 (second goal; NaN without one), cuts, seconds, mode, levels
%   (struct array: level, status, objective, bound), soft_met, soft_pairs,
%   bounds_applied (goals whose bound was used), held_last (the last
%   level's value in hold_plan; NaN without one).
%
%   Errors: retune:cpsat (bad input, no Python, no ortools, no plan).
%
%   Built-ins: writetable, readtable, system, jsondecode, pyenv. The solver
%   is OR-Tools CP-SAT (no MATLAB equivalent without the Optimization
%   Toolbox; intlinprog considered).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    records table
    rows table
    opts.mode (1, 1) string {mustBeMember(opts.mode, ["any", "sequenced", "phased", "ordered"])} = "sequenced"
    opts.seconds (1, 1) double {mustBePositive} = 60
    opts.workers (1, 1) double {mustBeInteger, mustBePositive} = 2
    opts.max_rounds (1, 1) double {mustBeInteger, mustBePositive} = 100
    opts.seed (1, 1) double {mustBeInteger, mustBeGreaterThanOrEqual(opts.seed, -1)} = -1
    opts.dtime (1, 1) double {mustBeNonnegative, mustBeFinite} = 0
    opts.python (1, 1) string = ""
    opts.script (1, 1) string = ""
    opts.work_folder (1, 1) string = ""
    opts.soft_rows table = table()
    opts.bounds table = table()
    opts.hold_plan table = table()
    opts.steps_clear (1, 1) logical = false
end
need = ["record_id", "group", "step", "current_freq_mhz", "cand_lo_mhz", "cand_hi_mhz"];
missing = setdiff(need, string(records.Properties.VariableNames));
if ~isempty(missing)
    error("retune:cpsat", "records needs columns: %s.", strjoin(missing, ", "));
end
if ~all(ismember(["a", "b", "required_mhz"], string(rows.Properties.VariableNames)))
    error("retune:cpsat", "rows needs columns a, b, required_mhz.");
end
R = records;
R.record_id = string(R.record_id);
R.group = string(R.group);
mv = R.step > 0;
defaults = struct(w_move=double(mv), bonus_at_or_above_mhz=NaN, w_bonus=0, penalty_below_mhz=NaN, w_penalty=0, hint_freq_mhz=NaN, ...
    must_move=0, w_keep=0, w2_stay=0, w2_freq=0, w2_below=0, thr2_below_mhz=NaN, w2_above=0, thr2_at_or_above_mhz=NaN, w2_over=0, thr2_over_mhz=NaN);
for v = string(fieldnames(defaults))'    % fill optional columns; built-ins considered: addvars per column
    if ~ismember(v, string(R.Properties.VariableNames))
        d = defaults.(v);
        if isscalar(d), d = repmat(d, height(R), 1); end
        R.(v) = d;
    end
end
if numel(unique(R.record_id)) ~= height(R)
    error("retune:cpsat", "record_id values must be unique.");
end
bad = R.record_id(~isfinite(R.current_freq_mhz));
if ~isempty(bad)
    error("retune:cpsat", "current_freq_mhz must be a finite number: %s.", strjoin(bad, ", "));
end
bad = R.record_id(~(isfinite(R.step) & R.step == round(R.step) & R.step >= 0));
if ~isempty(bad)
    error("retune:cpsat", "step must be an integer at least 0: %s.", strjoin(bad, ", "));
end
lo = R.cand_lo_mhz; hi = R.cand_hi_mhz;
bad = R.record_id(mv & ~(isfinite(lo) & isfinite(hi) & lo == round(lo) & hi == round(hi) & lo <= hi));
if ~isempty(bad)
    error("retune:cpsat", "Movers need integer cand_lo_mhz <= cand_hi_mhz (1 MHz channels): %s.", strjoin(bad, ", "));
end
if any(mv)
    [g, gname] = findgroups(R.group(mv));
    n_steps = splitapply(@(x) numel(unique(x)), R.step(mv), g);   % built-ins considered: groupsummary (same result, more code)
    if any(n_steps > 1)
        error("retune:cpsat", "Every mover of a group needs the same step: %s.", strjoin(gname(n_steps > 1), ", "));
    end
end
if ismember("forbid_mhz", string(R.Properties.VariableNames))
    R.forbid_mhz = string(R.forbid_mhz); R.forbid_mhz(ismissing(R.forbid_mhz)) = "";
    okf = R.forbid_mhz == "" | matches(R.forbid_mhz, regexpPattern("\d+-\d+(;\d+-\d+)*"));
    if ~all(okf)
        error("retune:cpsat", "forbid_mhz must be lo-hi ranges in whole MHz separated by "";"": %s.", strjoin(R.record_id(~okf), ", "));
    end
else
    R.forbid_mhz = strings(height(R), 1);
end
if any(R.w_keep > 0 & ~mv)
    error("retune:cpsat", "An optional record (w_keep above 0) must be able to move (step above 0): %s.", ...
        strjoin(R.record_id(R.w_keep > 0 & ~mv), ", "));
end
E = table(string(rows.a), string(rows.b), rows.required_mhz, VariableNames=["a", "b", "required_mhz"]);
if ~isnumeric(E.required_mhz) || any(~isfinite(E.required_mhz) | E.required_mhz < 0)
    error("retune:cpsat", "required_mhz must be a finite number at least 0.");
end
if ~all(ismember([E.a; E.b], R.record_id))
    error("retune:cpsat", "rows name a record that isn't in records.");
end
py_exe = opts.python;
if py_exe == ""
    pe = pyenv;
    py_exe = string(pe.Executable);
end
if py_exe == "" || ~isfile(py_exe)
    error("retune:cpsat", "No Python found; set pyenv or opts.python.");
end
script = opts.script;
if script == ""
    script = fullfile(fileparts(fileparts(fileparts(mfilename("fullpath")))), "python", "cpsat_assign_rev1.py");
end
if ~isfile(script)
    error("retune:cpsat", "Solver script not found: %s", script);
end
wf = opts.work_folder;
if wf == ""
    wf = string(tempname);
end
if ~isfolder(wf), mkdir(wf); end
fr = fullfile(wf, "records.csv");
fe = fullfile(wf, "rows.csv");
fo = fullfile(wf, "plan.csv");
fs = fullfile(wf, "status.json");
cols = ["record_id", "group", "step", "current_freq_mhz", "cand_lo_mhz", "cand_hi_mhz", "w_move", ...
    "bonus_at_or_above_mhz", "w_bonus", "penalty_below_mhz", "w_penalty", "hint_freq_mhz", "must_move", "w_keep", ...
    "w2_stay", "w2_freq", "w2_below", "thr2_below_mhz", "w2_above", "thr2_at_or_above_mhz", "w2_over", "thr2_over_mhz"];
lcols = string(R.Properties.VariableNames(~cellfun(@isempty, regexp(R.Properties.VariableNames, '^L\d+_', 'once'))));
xcols = intersect(["xg_group", "forbid_mhz"], string(R.Properties.VariableNames), "stable");    % text columns
T = R(:, [cols lcols xcols]);
for v = xcols
    T.(v) = string(T.(v)); T.(v)(ismissing(T.(v))) = "";
end
for v = cols(3:end)    % full precision; built-ins considered: writetable has no precision option
    T.(v) = compose("%.17g", double(T.(v)));
end
for v = lcols          % extra goal levels: numbers, or lists separated by ";"
    if isnumeric(T.(v))
        x = compose("%.17g", double(T.(v))); x(~isfinite(double(T.(v)))) = "";
        T.(v) = x;
    else
        T.(v) = string(T.(v)); T.(v)(ismissing(T.(v))) = "";
    end
end
writetable(T, fr);
writetable(E, fe);
soft_arg = "";
if height(opts.soft_rows) > 0
    if ~all(ismember(["a", "b", "soft_mhz", "w_soft", "level"], string(opts.soft_rows.Properties.VariableNames)))
        error("retune:cpsat", "soft_rows needs columns a, b, soft_mhz, w_soft, level.");
    end
    Sr = opts.soft_rows(:, ["a", "b", "soft_mhz", "w_soft", "level"]);
    Sr.a = string(Sr.a); Sr.b = string(Sr.b);
    fsr = fullfile(wf, "soft_rows.csv");
    writetable(Sr, fsr);
    soft_arg = sprintf(' "%s"', fsr);
end
bound_arg = "";
if height(opts.bounds) > 0
    % goal bounds from a looser, nested problem (cpsat_nesting_rev1 checks the nesting)
    if ~all(ismember(["goal", "upper", "ref"], string(opts.bounds.Properties.VariableNames)))
        error("retune:cpsat", "bounds needs columns goal, upper, ref.");
    end
    fb = fullfile(wf, "bounds.csv");
    Bt = opts.bounds(:, ["goal", "upper", "ref"]);
    Bt.upper = compose("%.17g", double(Bt.upper)); Bt.ref = compose("%.17g", double(Bt.ref));
    writetable(Bt, fb);
    if soft_arg == "", soft_arg = ' ""'; end
    bound_arg = sprintf(' "%s"', fb);
end
cmd = sprintf('"%s" "%s" "%s" "%s" "%s" "%s" %s %g %d %d%s%s 2>&1', py_exe, script, fr, fe, fo, fs, opts.mode, ...
    opts.seconds, opts.workers, opts.max_rounds, soft_arg, bound_arg);
if opts.seed >= 0
    cmd = strrep(cmd, ' 2>&1', sprintf(' --seed=%d 2>&1', opts.seed));
end
if opts.dtime > 0
    cmd = strrep(cmd, ' 2>&1', sprintf(' --dtime=%.17g 2>&1', opts.dtime));
end
if height(opts.hold_plan) > 0
    need = ["record_id", "moved", "new_freq_mhz", "released"];
    if ~all(ismember(need, string(opts.hold_plan.Properties.VariableNames)))
        error("retune:cpsat", "hold_plan needs columns %s.", strjoin(need, ", "));
    end
    Hp = opts.hold_plan(:, need);
    Hp.record_id = string(Hp.record_id); Hp.moved = double(Hp.moved); Hp.released = double(Hp.released);
    Hp.new_freq_mhz = compose("%.17g", double(Hp.new_freq_mhz));
    fh = fullfile(wf, "hold_plan.csv");
    writetable(Hp, fh);
    cmd = strrep(cmd, ' 2>&1', sprintf(' "--hold-from=%s" 2>&1', fh));
end
if opts.steps_clear
    cmd = strrep(cmd, ' 2>&1', ' --steps-clear 2>&1');
end
[st, out] = system(cmd);
if st ~= 0
    if contains(out, "No module named 'ortools'")
        error("retune:cpsat", "Python at %s has no ortools; run: %s -m pip install --user ortools", py_exe, py_exe);
    end
    error("retune:cpsat", "CP-SAT run failed: %s", strtrim(out));
end
info = jsondecode(fileread(fs));
po = detectImportOptions(fo, Delimiter=",", TextType="string");
po = setvartype(po, "record_id", "string");     % IDs like "001" or "08081e4" stay text
plan = readtable(fo, po);
[~, k] = ismember(R.record_id, plan.record_id);
plan = plan(k, :);
if ~ismember("switch_seq", string(plan.Properties.VariableNames)) || ~isnumeric(plan.switch_seq)
    plan.switch_seq = str2double(string(plan.switch_seq));
end
if ~ismember("released", string(plan.Properties.VariableNames))
    plan.released = zeros(height(plan), 1);
end
o2 = NaN; b2 = NaN;
if isfield(info, "objective2") && ~isempty(info.objective2), o2 = info.objective2; end
if isfield(info, "bound2") && ~isempty(info.bound2), b2 = info.bound2; end
st1 = string(info.status);
if isfield(info, "status_first"), st1 = string(info.status_first); end
lv = struct("level", {}, "status", {}, "objective", {}, "bound", {}, "work", {}, "stopped_by", {}, "seconds", {});
if isfield(info, "levels") && ~isempty(info.levels)
    for q = 1:numel(info.levels)
        e = info.levels(q); if iscell(info.levels), e = info.levels{q}; end
        ob = NaN; bd = NaN;
        if ~isempty(e.objective), ob = e.objective; end
        if ~isempty(e.bound), bd = e.bound; end
        wk = NaN; sb = ""; sec = NaN;
        if isfield(e, "work") && ~isempty(e.work), wk = e.work; end
        if isfield(e, "stopped_by") && ~isempty(e.stopped_by), sb = string(e.stopped_by); end
        if isfield(e, "seconds") && ~isempty(e.seconds), sec = e.seconds; end
        lv(end + 1) = struct(level=e.level, status=string(e.status), objective=ob, bound=bd, work=wk, stopped_by=sb, seconds=sec); %#ok<AGROW> few levels
    end
end
hl = NaN;    % the last level's value in the hold plan
if isfield(info, "held_last") && ~isempty(info.held_last), hl = info.held_last; end
sm = 0; sp = 0; ba = zeros(0, 1);
if isfield(info, "bounds_applied") && ~isempty(info.bounds_applied), ba = double(info.bounds_applied(:)); end
if isfield(info, "soft_met"), sm = info.soft_met; end
if isfield(info, "soft_pairs"), sp = info.soft_pairs; end
S = struct(plan=plan, status=string(info.status), status_first=st1, objective=info.objective, bound=info.bound, ...
    objective2=o2, bound2=b2, cuts=info.cuts, seconds=info.seconds, mode=string(info.mode), levels=lv, ...
    soft_met=sm, soft_pairs=sp, bounds_applied=ba, workers=opts.workers, seed=opts.seed, dtime=opts.dtime, ...
    wall_capped=isfield(info, "wall_capped") && logical(info.wall_capped), held_last=hl);
end
