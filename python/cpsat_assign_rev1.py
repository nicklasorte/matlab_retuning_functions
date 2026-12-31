"""Frequency assignment with OR-Tools CP-SAT, called by cpsat_assign_rev1.m.

Usage: python3 cpsat_assign_rev1.py records.csv rows.csv out.csv status.json
       mode seconds workers max_rounds [soft_rows.csv] [bounds.csv] [--seed=N] [--dtime=N]
       [--hold-from=plan.csv] [--steps-clear]

--hold-from=plan.csv (mode "ordered"; record_id, moved, new_freq_mhz,
  released for every mover): a plan of this problem. Every goal but the last
  level is held at the value it has in that plan (status HELD; FEASIBLE when
  the value wasn't proven in time), and only the last level is solved, over
  every plan that keeps those values, starting from the given plan and never
  worse than it. A plan that doesn't meet this problem's rules stops the run.
  The plan fixes the frequencies, not the switch order or which soft pairs
  count, so put soft pairs' levels before a level that their order costs
  (L<k>_w_cross).
--steps-clear (mode "ordered"): a lower-step record's new frequency clears
  every higher-step mover's current frequency, as in mode "phased", so a
  lower step never waits for a higher one.

records.csv columns (one row per record):
  record_id, group (records of one radar switch together), step (0 never
  moves; movers 1, 2, ...), current_freq_mhz, cand_lo_mhz, cand_hi_mhz
  (integer channel range on a 1 MHz grid), w_move (objective weight when
  the record moves), bonus_at_or_above_mhz and w_bonus (extra weight when
  the record moves to at least that frequency; NaN for none),
  penalty_below_mhz and w_penalty (weight subtracted when the record moves
  below that frequency; NaN for none), hint_freq_mhz (NaN for none),
  must_move (optional; 1 = the record's radar must move, so a plan without
  it is infeasible; an optional record also meets it by being released,
  since a released record counts as cleared), w_keep (optional; above 0 makes the record optional:
  the solver may release it, and a released record binds nothing; each
  kept optional record earns w_keep, and a released record earns its
  w_move as if it moved, since it no longer sits on its frequency. Only a
  record that can move (step above 0) may be optional).
  forbid_mhz (optional; text "lo-hi;lo-hi", inclusive whole MHz): channels
  the record's new frequency may not take. A record whose every candidate
  channel is forbidden can't move (with must_move set, the plan is
  infeasible).
  Second goal (optional; ranks plans tied on the first goal): w2_stay
  (credit when the record doesn't move), w2_freq (credit per MHz of the
  record's new frequency when it moves), w2_below with thr2_below_mhz
  (weight subtracted when it moves below that frequency), w2_above with
  thr2_at_or_above_mhz (weight subtracted when it moves to that frequency
  or higher), w2_over with thr2_over_mhz (weight subtracted per MHz of
  the new frequency above that frequency when it moves). When any is set, the first goal is solved, held at its best
  value, and the second goal is maximized (lexicographic). Weights are
  rounded to integers.
  Extra goal levels (optional; solved after the first and second goals,
  lowest level number first, each with every goal above held at its best
  value and its own time budget of `seconds`): columns L<k>_below_mhz with
  L<k>_w_below (lists separated by ";": weight subtracted when the
  record's end frequency is below each threshold), L<k>_short_mhz with
  L<k>_w_short (weight per MHz the end frequency falls short of each
  threshold), L<k>_over_mhz with L<k>_w_over (weight per MHz above each
  threshold), L<k>_w_move (weight added when the record moves; negative
  to discourage moving), L<k>_w_cross (weight per switch rule whose later
  radar is this record and whose earlier radar has a different xg_group,
  for example the agency: fewest rules across agencies), L<k>_w_waves
  (weight per switch wave over the radars that carry it: fewest waves).
  L<k>_first_groups with L<k>_w_first (lists separated by ";": the groups
  the record belongs to and each group's weight, the same on every record
  of a group): the level earns a group's weight when every record of the
  group is cleared (moved, or released) and no switch rule makes its radar
  wait for another radar, so it can switch in the first wave (for example,
  an urban area's ATC radars; Nick, December 22, 2026).
  The last three need mode "ordered". The end frequency is the new frequency when the
  record moves and its current frequency when it stays; a released
  record earns nothing. k is an integer of at least 3. A level whose solve
  finds no plan keeps the plan of the level above and stops the levels.
bounds.csv (optional; "" for soft_rows.csv when there are none): goal, upper,
  ref, one row per goal (1 first goal, 2 second goal, k a level), from a
  looser problem whose feasible plans include every plan of this one
  (same records and goals, candidate ranges inside its ranges, every row
  at least its value). While every goal solved so far equals the looser
  problem's value (ref), the next goal's best value can't exceed the
  looser problem's proven bound (upper), so that bound is added as a
  constraint (switched on by a literal fixed to true): it lets the solver prove a goal
  best as soon as it reaches the bound. If a solve with the bounds
  is infeasible, it is solved again without them: feasible then means a
  bound was wrong (the problems aren't nested) and the run stops
  ("contradicts"); infeasible means the problem has no plan. A wrong
  bound that some plan still meets caps the goal without an error, so the
  caller must check the nesting before passing bounds.
soft_rows.csv (optional): a, b, soft_mhz, w_soft, level. A soft pair is
  met when the two records end at least soft_mhz apart and, in mode
  "ordered", stay at least soft_mhz apart during the switch (a moved
  record's new frequency within soft_mhz of the other moved record's
  current frequency makes that record's radar switch first); in mode
  "any", a moved record's new frequency also clears the other mover's
  current frequency, except a lower step's current frequency for a
  higher-step record. Mode "phased" uses the "any" rule: steps switch in
  order, and inside a step each new frequency clears the other mover's
  current frequency (no order is planned for soft pairs, so a met pair
  never adds a switch precedence). Each met pair earns w_soft at goal
  level `level` (at least 3). A pair with a released record counts as
  met. Mode "sequenced" doesn't take soft rows.
rows.csv columns: a, b, required_mhz (one row per record pair; the larger
  value is used when a pair appears twice; finite and at least 0).

Checks (exit with a message): unique record_id; finite current_freq_mhz;
integer step at least 0; for movers, integer cand_lo_mhz <= cand_hi_mhz;
one step for every mover of a group; finite required_mhz at least 0.

Rules:
  - A record that never moves keeps its current frequency; every moved
    record clears it.
  - Two moved records of different radars: |f_a - f_b| >= r. Records of
    one radar meet their row new to new and move or stay together; a
    record of the radar that never moves (step 0) binds its movers at its
    current frequency.
  - A mover that stays keeps its current frequency; every moved record
    clears it.
  - mode "any": every moved record also clears every other mover's current
    frequency, except a lower step's current frequency for a higher-step
    record (that step has finished).
  - mode "phased": steps switch in order (every step-1 radar before any
    step-2 radar); inside a step the solver plans the order as in
    "sequenced". So a lower-step record's new frequency clears every
    higher-step mover's current frequency, and a higher-step record never
    has to clear a lower step's current frequency.
  - mode "sequenced": radars switch in a planned order. After each solve,
    a topological sort orders the moved radars (one whose new frequency is
    within r of another's current frequency switches after it, lower steps
    first, then current frequency high to low); a cycle gets a cut and the
    model is solved again.
  - mode "ordered": the same rule as "sequenced", modeled directly. Each
    moving radar gets an integer switch position; when a moved record's
    new frequency is within r of another moved, kept record's current
    frequency, its radar switches later (position greater). The order is
    part of the model, so one solve gives an acyclic plan, the bound
    covers the order, and no cycle cuts are needed. The written
    switch_seq is a topological order of the plan, as in "sequenced".
Frequencies off the 1 MHz grid are handled exactly.

Output: out.csv (record_id, moved, new_freq_mhz, switch_seq, released) and
status.json (status, status_first, objective, bound, cuts, seconds, mode,
levels: one entry per extra level with level, status, objective, bound,
work (deterministic time spent), seconds (wall time) and stopped_by (optimal, work_limit,
wall_limit or cycle_left); dtime and wall_capped (true when a solve under
--dtime stopped at the wall cap, so the plan may not repeat)).
status_first is the first goal's solve; status is the weaker of the two
solves (FEASIBLE if either is FEASIBLE). Second-goal terms count only kept
records: a released record earns none.
"""
import csv, sys, json, math, time, collections
from ortools.sat.python import cp_model


def weaker_status(first, second):
    """Status of a two-goal solve: the weaker of the two (red team RT-03).

    first and second are CP-SAT status codes; OPTIMAL only when both are."""
    return second if first == cp_model.OPTIMAL else first


def num(x):
    try:
        v = float(x)
        return v if math.isfinite(v) else None
    except (TypeError, ValueError):
        return None


def main():
    # --seed=N anywhere: fixed search seed (with one worker the solve repeats)
    # --dtime=N anywhere: work-based (deterministic) limit per goal level, in
    # CP-SAT deterministic time units; `seconds` is then only a wall cap
    # (per extra level; the first two goals share one cap from the start,
    # as without --dtime). With one worker and a seed, a level stopped by
    # the work limit gives the same plan on every run of the same OR-Tools
    # build; one stopped by the wall cap may not. With more than one worker
    # the limit isn't exact and the plan doesn't repeat (red team RT-11).
    seed = -1
    dtime = 0.0
    hold_f, steps_clear = '', False
    argv = []
    for a in sys.argv:
        if a.startswith('--seed='):
            seed = int(a.split('=', 1)[1])
        elif a.startswith('--dtime='):
            dtime = float(a.split('=', 1)[1])
            if not dtime > 0:
                sys.exit('--dtime must be above 0')
        elif a.startswith('--hold-from='):
            hold_f = a.split('=', 1)[1]
        elif a == '--steps-clear':
            steps_clear = True
        else:
            argv.append(a)
    sys.argv = argv
    rec_f, rows_f, out_f, status_f, mode = sys.argv[1:6]
    seconds, workers, max_rounds = float(sys.argv[6]), int(sys.argv[7]), int(sys.argv[8])
    soft_f = sys.argv[9] if len(sys.argv) > 9 else ''
    bounds_f = sys.argv[10] if len(sys.argv) > 10 else ''
    bounds = {}
    if bounds_f:
        for r in csv.DictReader(open(bounds_f)):
            bounds[int(float(r['goal']))] = (float(r['upper']), float(r['ref']))
    if mode not in ('any', 'sequenced', 'phased', 'ordered'):
        sys.exit('mode must be any, sequenced, phased, or ordered')
    if (hold_f or steps_clear) and mode != 'ordered':
        sys.exit('--hold-from and --steps-clear need mode ordered')
    if hold_f and bounds_f:
        sys.exit("--hold-from doesn't take bounds")
    R = list(csv.DictReader(open(rec_f)))
    ids = [r['record_id'] for r in R]
    if len(set(ids)) != len(ids):
        sys.exit('record_id values must be unique')
    rec = {r['record_id']: r for r in R}

    def whole(x):               # an integer value, or None
        v = num(x)
        return int(v) if v is not None and v == int(v) else None

    bad = [i for i in ids if num(rec[i]['current_freq_mhz']) is None]
    if bad:
        sys.exit('current_freq_mhz must be a finite number: ' + ', '.join(bad))
    bad = [i for i in ids if whole(rec[i]['step']) is None or whole(rec[i]['step']) < 0]
    if bad:
        sys.exit('step must be an integer at least 0: ' + ', '.join(bad))
    cur = {i: float(rec[i]['current_freq_mhz']) for i in ids}
    step = {i: whole(rec[i]['step']) for i in ids}
    grp = {i: rec[i]['group'] for i in ids}
    mover = [i for i in ids if step[i] > 0]
    mset = set(mover)
    bad = [i for i in mover if whole(rec[i]['cand_lo_mhz']) is None or whole(rec[i]['cand_hi_mhz']) is None
           or whole(rec[i]['cand_lo_mhz']) > whole(rec[i]['cand_hi_mhz'])]
    if bad:
        sys.exit('movers need integer cand_lo_mhz <= cand_hi_mhz (1 MHz channels): ' + ', '.join(bad))
    gsteps = collections.defaultdict(set)
    for i in mover:
        gsteps[grp[i]].add(step[i])
    bad = sorted(g for g, v in gsteps.items() if len(v) > 1)
    if bad:
        sys.exit('every mover of a group needs the same step: ' + ', '.join(bad))
    opt = {i for i in ids if (num(rec[i].get('w_keep')) or 0) > 0}
    if opt - mset:
        sys.exit('an optional record (w_keep above 0) must be able to move (step above 0): ' + ', '.join(sorted(opt - mset)))
    req = collections.defaultdict(float)
    for e in csv.DictReader(open(rows_f)):
        a, b, r = e['a'], e['b'], num(e['required_mhz'])
        if a not in rec or b not in rec:
            sys.exit(f'row names an unknown record: {a}, {b}')
        if r is None or r < 0:
            sys.exit(f'required_mhz must be a finite number at least 0: {a}, {b}, {e["required_mhz"]}')
        if r > 0 and a != b:
            k = tuple(sorted((a, b)))
            req[k] = max(req[k], r)

    soft = []
    if soft_f:
        if mode not in ('any', 'ordered', 'phased'):
            sys.exit('soft rows need mode any, ordered, or phased')
        for e in csv.DictReader(open(soft_f)):
            a, b = e['a'], e['b']
            sm, ws, lv = num(e['soft_mhz']), num(e['w_soft']), num(e['level'])
            if a not in rec or b not in rec or a == b:
                sys.exit(f'soft row names an unknown record or one record twice: {a}, {b}')
            if sm is None or sm <= 0 or ws is None or lv is None or lv != int(lv) or lv < 3:
                sys.exit(f'soft row needs soft_mhz above 0, a finite w_soft, and an integer level of at least 3: {a}, {b}')
            if a not in mset and b not in mset:
                continue        # neither can move: nothing to decide
            soft.append((a, b, sm, ws, int(lv)))

    def lists(i, key):
        v = rec[i].get(key)
        if v is None or str(v).strip() in ('', 'NaN', 'nan'):
            return []
        out = [num(x) for x in str(v).split(';')]
        if any(x is None for x in out):
            sys.exit(f'{key} must be numbers separated by ";": {i}')
        return out
    import re
    level_ids = sorted({int(mm.group(1)) for k in R[0] for mm in [re.match(r'L(\d+)_', k)] if mm})
    if any(k < 3 for k in level_ids):
        sys.exit('extra goal levels are numbered 3 and up')

    def clear_limits(c, r):
        return math.floor(c - r + 1e-9), math.ceil(c + r - 1e-9)

    def gap(r):  # two integer channels: |f - g| >= r  <=>  |f - g| >= ceil(r)
        return math.ceil(r - 1e-9)

    def forbidden(i):   # optional column forbid_mhz: "lo-hi;lo-hi", inclusive whole MHz
        txt = (rec[i].get('forbid_mhz') or '').strip()
        out = set()
        for part in filter(None, txt.split(';')):
            mm = re.fullmatch(r'(\d+)-(\d+)', part.strip())
            if not mm or int(mm.group(1)) > int(mm.group(2)):
                sys.exit(f'forbid_mhz of {i} must be lo-hi ranges separated by ";" (got {txt})')
            out |= set(range(int(mm.group(1)), int(mm.group(2)) + 1))
        return out

    def allowed(i):
        lo, hi = int(float(rec[i]['cand_lo_mhz'])), int(float(rec[i]['cand_hi_mhz']))
        vals = set(range(lo, hi + 1)) - forbidden(i)
        for (x, y), r in req.items():
            if i not in (x, y):
                continue
            j = y if x == i else x
            if grp[j] == grp[i] and j in mset:
                continue    # movers of one radar: new to new (constraints below); a fixed record of the radar binds here
            if j in opt:
                continue    # an optional record binds only while kept (constraints below)
            if j not in mset or (mode == 'any' and not (step[j] < step[i])):
                a, b = clear_limits(cur[j], r)
                vals -= set(range(a + 1, b))
        return sorted(vals)

    m = cp_model.CpModel()
    f, mv, gmv = {}, {}, {}
    act = {i: m.NewBoolVar(f'keep_{i}') for i in mover if i in opt}

    def on(i):              # literals that hold while record i is kept
        return [act[i]] if i in act else []

    for i in mover:
        g = grp[i]
        if g not in gmv:
            gmv[g] = m.NewBoolVar(f'mv_{g}')
        mv[i] = gmv[g]
        vals = allowed(i)
        if not vals:
            m.Add(mv[i] == 0).OnlyEnforceIf(on(i))    # an optional record may still be released
            vals = [int(float(rec[i]['cand_lo_mhz']))]
        f[i] = m.NewIntVarFromDomain(cp_model.Domain.FromValues(vals), f'f_{i}')

    spos = {}
    flex_pairs = []             # (p, q, clr, extra): q's new frequency may sit within r of p's current one
    if mode == 'ordered':
        n_g = len(gmv)
        spos = {g: m.NewIntVar(0, max(n_g - 1, 0), f'pos_{g}') for g in gmv}

    def apart_from_value(i, c, r, extra):
        a, b = clear_limits(c, r)
        z = m.NewBoolVar('')
        m.Add(f[i] >= b).OnlyEnforceIf([z, mv[i]] + on(i) + extra)
        m.Add(f[i] <= a).OnlyEnforceIf([z.Not(), mv[i]] + on(i) + extra)

    for (x, y), r in req.items():
        if x in mset and y in mset:
            z = m.NewBoolVar('')
            both = on(x) + on(y)
            if grp[x] == grp[y]:
                m.Add(f[x] - f[y] >= gap(r)).OnlyEnforceIf([z, mv[x]] + both)
                m.Add(f[y] - f[x] >= gap(r)).OnlyEnforceIf([z.Not(), mv[x]] + both)
                continue
            m.Add(f[x] - f[y] >= gap(r)).OnlyEnforceIf([z, mv[x], mv[y]] + both)
            m.Add(f[y] - f[x] >= gap(r)).OnlyEnforceIf([z.Not(), mv[x], mv[y]] + both)
            apart_from_value(x, cur[y], r, [mv[y].Not()] + on(y))
            apart_from_value(y, cur[x], r, [mv[x].Not()] + on(x))
            if mode == 'ordered':
                for p_, q_ in ((x, y), (y, x)):
                    # q_'s new frequency within r of p_'s current one: p_'s
                    # radar switches first. Skipped when q_'s range can't
                    # come that close.
                    a, b = clear_limits(cur[p_], r)
                    lo_q, hi_q = int(float(rec[q_]['cand_lo_mhz'])), int(float(rec[q_]['cand_hi_mhz']))
                    if hi_q <= a or lo_q >= b:
                        continue
                    clr = m.NewBoolVar('')
                    side = m.NewBoolVar('')
                    m.Add(f[q_] >= b).OnlyEnforceIf([clr, side])
                    m.Add(f[q_] <= a).OnlyEnforceIf([clr, side.Not()])
                    m.Add(spos[grp[q_]] >= spos[grp[p_]] + 1).OnlyEnforceIf([mv[p_], mv[q_], clr.Not()] + on(p_) + on(q_))
                    flex_pairs.append((p_, q_, clr, []))
            if (mode == 'phased' or steps_clear) and step[x] != step[y]:
                lo_, hi_ = (x, y) if step[x] < step[y] else (y, x)
                # the lower step switches while the higher step is still on
                # its current frequency
                apart_from_value(lo_, cur[hi_], r, [mv[hi_]] + on(hi_))
            if mode == 'any':
                # an optional mover's current frequency binds the other
                # mover while kept (the static domain filter skips it)
                if y in opt and not (step[y] < step[x]):
                    apart_from_value(x, cur[y], r, [mv[y]] + on(y))
                if x in opt and not (step[x] < step[y]):
                    apart_from_value(y, cur[x], r, [mv[x]] + on(x))

    terms = []
    for i in mover:
        w = num(rec[i].get('w_move'))
        if w:
            if i in act:            # cleared: moved while kept, or released
                c = m.NewBoolVar('')
                m.AddBoolOr([mv[i], act[i].Not()]).OnlyEnforceIf(c)
                terms.append(int(round(w)) * c)
            else:
                terms.append(int(round(w)) * mv[i])
        if i in act:
            terms.append(int(round(num(rec[i].get('w_keep')))) * act[i])
        thr, wb = num(rec[i].get('bonus_at_or_above_mhz')), num(rec[i].get('w_bonus'))
        if thr is not None and wb:
            u = m.NewBoolVar('')
            m.Add(f[i] >= math.ceil(thr - 1e-9)).OnlyEnforceIf(u)
            m.AddImplication(u, mv[i])
            if i in act:
                m.AddImplication(u, act[i])
            terms.append(int(round(wb)) * u)
        thr, wp = num(rec[i].get('penalty_below_mhz')), num(rec[i].get('w_penalty'))
        if thr is not None and wp:
            lowb = m.NewBoolVar('')
            m.Add(f[i] <= math.ceil(thr - 1e-9) - 1).OnlyEnforceIf(lowb)
            m.Add(f[i] >= math.ceil(thr - 1e-9)).OnlyEnforceIf(lowb.Not())
            t = m.NewBoolVar('')
            m.AddBoolAnd([lowb, mv[i]] + on(i)).OnlyEnforceIf(t)
            m.AddBoolOr([lowb.Not(), mv[i].Not()] + [a.Not() for a in on(i)]).OnlyEnforceIf(t.Not())
            terms.append(-int(round(wp)) * t)
    for i in mover:
        mm = num(rec[i].get('must_move'))
        if mm:
            m.Add(mv[i] == 1)
    obj1 = sum(terms) if terms else 0
    m.Maximize(obj1)
    for i in mover:
        h = num(rec[i].get('hint_freq_mhz'))
        if h is not None:
            m.AddHint(f[i], int(round(h)))

    def both(lits):                         # a literal true exactly when every lit holds
        if len(lits) == 1:
            return lits[0]
        t = m.NewBoolVar('')
        m.AddBoolAnd(lits).OnlyEnforceIf(t)
        m.AddBoolOr([x.Not() for x in lits]).OnlyEnforceIf(t.Not())
        return t

    def flag_below(i, thr, mk):             # moved, kept, and f < thr
        lowb = m.NewBoolVar('')
        m.Add(f[i] <= math.ceil(thr - 1e-9) - 1).OnlyEnforceIf(lowb)
        m.Add(f[i] >= math.ceil(thr - 1e-9)).OnlyEnforceIf(lowb.Not())
        return both([lowb, mk])

    # Second goal: only kept records count (red team RT-02); a released
    # record earns no credit and no penalty.
    terms2 = []
    for i in mover:
        keys = ('w2_stay', 'w2_freq', 'w2_below', 'w2_above', 'w2_over')
        if not any(num(rec[i].get(k)) for k in keys):
            continue
        mk = both([mv[i]] + on(i))              # moved while kept
        w = num(rec[i].get('w2_stay'))
        if w:
            terms2.append(int(round(w)) * both([mv[i].Not()] + on(i)))
        w = num(rec[i].get('w2_freq'))
        if w:
            hi = int(float(rec[i]['cand_hi_mhz']))
            gv = m.NewIntVar(0, max(hi, 0), '')
            m.Add(gv == f[i]).OnlyEnforceIf(mk)
            m.Add(gv == 0).OnlyEnforceIf(mk.Not())
            terms2.append(int(round(w)) * gv)
        thr, w = num(rec[i].get('thr2_below_mhz')), num(rec[i].get('w2_below'))
        if thr is not None and w:
            terms2.append(-int(round(w)) * flag_below(i, thr, mk))
        thr, w = num(rec[i].get('thr2_at_or_above_mhz')), num(rec[i].get('w2_above'))
        if thr is not None and w:
            t = flag_below(i, thr, mk)          # moved, kept, below thr
            terms2.append(-int(round(w)) * (mk - t))   # moved, kept, at or above thr
        thr, w = num(rec[i].get('thr2_over_mhz')), num(rec[i].get('w2_over'))
        if thr is not None and w:
            hi = int(float(rec[i]['cand_hi_mhz']))
            over = m.NewIntVar(0, max(hi - int(math.floor(thr)), 0), '')
            m.Add(over >= f[i] - int(math.floor(thr))).OnlyEnforceIf(mk)    # MHz above thr; 0 when not moved or released
            terms2.append(-int(round(w)) * over)

    # Extra goal levels (L<k>_ columns and soft rows)
    lvl_terms = collections.defaultdict(list)

    for i in mover:
        mk = both([mv[i]] + on(i))
        sk = both([mv[i].Not()] + on(i))
        c = cur[i]
        hi = int(float(rec[i]['cand_hi_mhz'])); lo = int(float(rec[i]['cand_lo_mhz']))
        for k in level_ids:
            th, wt = lists(i, f'L{k}_below_mhz'), lists(i, f'L{k}_w_below')
            if len(th) != len(wt):
                sys.exit(f'L{k}_below_mhz and L{k}_w_below need the same length: {i}')
            for t, w in zip(th, wt):
                if w:
                    lvl_terms[k].append(-int(round(w)) * flag_below(i, t, mk))
                    if c < t:
                        lvl_terms[k].append(-int(round(w)) * sk)
            th, wt = lists(i, f'L{k}_short_mhz'), lists(i, f'L{k}_w_short')
            if len(th) != len(wt):
                sys.exit(f'L{k}_short_mhz and L{k}_w_short need the same length: {i}')
            for t, w in zip(th, wt):
                if w:
                    sh = m.NewIntVar(0, max(int(math.ceil(t)) - lo, 0), '')
                    m.Add(sh >= int(math.ceil(t - 1e-9)) - f[i]).OnlyEnforceIf(mk)
                    lvl_terms[k].append(-int(round(w)) * sh)
                    if c < t:
                        lvl_terms[k].append(-int(math.ceil(w * (t - c) - 1e-9)) * sk)
            th, wt = lists(i, f'L{k}_over_mhz'), lists(i, f'L{k}_w_over')
            if len(th) != len(wt):
                sys.exit(f'L{k}_over_mhz and L{k}_w_over need the same length: {i}')
            for t, w in zip(th, wt):
                if w:
                    ov = m.NewIntVar(0, max(hi - int(math.floor(t)), 0), '')
                    m.Add(ov >= f[i] - int(math.floor(t + 1e-9))).OnlyEnforceIf(mk)
                    lvl_terms[k].append(-int(round(w)) * ov)
                    if c > t:
                        lvl_terms[k].append(-int(math.ceil(w * (c - t) - 1e-9)) * sk)
            w = num(rec[i].get(f'L{k}_w_move'))
            if w:
                lvl_terms[k].append(int(round(w)) * mk)

    def mvl(i):                 # moved literal (constant false for a fixed record)
        return mv[i] if i in mset else None

    soft_lit = []
    for (a, b, sm, ws, lv) in soft:
        u = m.NewBoolVar(f'soft_{a}_{b}')
        soft_lit.append(u)
        lvl_terms[lv].append(int(round(ws)) * u)
        A, B = mvl(a), mvl(b)
        ka, kb = on(a) if A is not None else [], on(b) if B is not None else []
        if A is not None and B is not None and grp[a] == grp[b]:
            z = m.NewBoolVar('')
            m.Add(f[a] - f[b] >= gap(sm)).OnlyEnforceIf([u, z, A] + ka + kb)
            m.Add(f[b] - f[a] >= gap(sm)).OnlyEnforceIf([u, z.Not(), A] + ka + kb)
        elif A is not None and B is not None:
            z = m.NewBoolVar('')
            m.Add(f[a] - f[b] >= gap(sm)).OnlyEnforceIf([u, z, A, B] + ka + kb)
            m.Add(f[b] - f[a] >= gap(sm)).OnlyEnforceIf([u, z.Not(), A, B] + ka + kb)
            for p_, q_ in ((a, b), (b, a)):
                # q_ moved while p_ hasn't switched: q_'s new frequency within
                # sm of p_'s current one
                lo_c, hi_c = clear_limits(cur[p_], sm)
                if mode in ('any', 'phased'):
                    if step[p_] < step[q_]:
                        continue    # p_'s step has finished (the hard rule's exception)
                    zz = m.NewBoolVar('')
                    m.Add(f[q_] >= hi_c).OnlyEnforceIf([u, zz, mv[q_], mv[p_]] + ka + kb)
                    m.Add(f[q_] <= lo_c).OnlyEnforceIf([u, zz.Not(), mv[q_], mv[p_]] + ka + kb)
                else:
                    lq, hq = int(float(rec[q_]['cand_lo_mhz'])), int(float(rec[q_]['cand_hi_mhz']))
                    if hq <= lo_c or lq >= hi_c:
                        continue
                    if steps_clear and step[q_] < step[p_]:
                        # q_ never waits for p_: a met pair clears its current frequency
                        zz = m.NewBoolVar('')
                        m.Add(f[q_] >= hi_c).OnlyEnforceIf([u, zz, mv[q_], mv[p_]] + ka + kb)
                        m.Add(f[q_] <= lo_c).OnlyEnforceIf([u, zz.Not(), mv[q_], mv[p_]] + ka + kb)
                        continue
                    clr = m.NewBoolVar(''); side = m.NewBoolVar('')
                    m.Add(f[q_] >= hi_c).OnlyEnforceIf([clr, side])
                    m.Add(f[q_] <= lo_c).OnlyEnforceIf([clr, side.Not()])
                    m.Add(spos[grp[q_]] >= spos[grp[p_]] + 1).OnlyEnforceIf([u, mv[p_], mv[q_], clr.Not()] + ka + kb)
                    flex_pairs.append((p_, q_, clr, [u]))    # a met margin pair orders too (red team RT-02)
        for p_, q_, Q, kq, kp in ((a, b, B, kb, ka), (b, a, A, ka, kb)):
            # q_ moves, p_ stays (or is fixed): q_'s new frequency clears p_'s current one
            if Q is None or (A is not None and B is not None and grp[a] == grp[b]):
                continue
            P_ = mvl(p_)
            lo_c, hi_c = clear_limits(cur[p_], sm)
            zz = m.NewBoolVar('')
            stay = [P_.Not()] if P_ is not None else []
            m.Add(f[q_] >= hi_c).OnlyEnforceIf([u, zz, Q] + stay + kq + kp)
            m.Add(f[q_] <= lo_c).OnlyEnforceIf([u, zz.Not(), Q] + stay + kq + kp)
        if abs(cur[a] - cur[b]) < sm - 1e-9:
            # both stay on today's frequencies: not met
            lits = [x for x in (A, B) if x is not None]
            lits += [x.Not() for x in ka + kb]
            m.AddBoolOr(lits if lits else [u.Not()]).OnlyEnforceIf(u)

    # Flexibility levels (switch waves): L<k>_w_cross on the record whose new
    # frequency makes a rule p -> q (q here) counts each rule whose two
    # radars have different xg_group (agency); L<k>_w_waves counts the
    # switch waves (largest switch position + 1) of the radars that carry
    # it. Both need mode ordered (the position variables).
    flex_cross = {k: {i: num(rec[i].get(f'L{k}_w_cross')) or 0 for i in rec} for k in level_ids}
    flex_waves = {k: {i: num(rec[i].get(f'L{k}_w_waves')) or 0 for i in rec} for k in level_ids}
    first_w = {k: {} for k in level_ids}            # group -> weight
    first_of = {k: collections.defaultdict(list) for k in level_ids}   # group -> records
    for k in level_ids:
        for i in rec:
            gs = [x.strip() for x in str(rec[i].get(f'L{k}_first_groups') or '').split(';') if x.strip() and x.strip() != 'NaN']
            ws = lists(i, f'L{k}_w_first') if gs else []
            if len(gs) != len(ws):
                sys.exit(f'L{k}_first_groups and L{k}_w_first need the same length: {i}')
            for g_, w_ in zip(gs, ws):
                if g_ in first_w[k] and abs(first_w[k][g_] - w_) > 1e-9:
                    sys.exit(f'L{k}_w_first of group {g_} differs between records ({first_w[k][g_]:g} and {w_:g})')
                first_w[k][g_] = w_
                first_of[k][g_].append(i)
    has_first = any(any(w for w in first_w[k].values()) for k in level_ids)
    if has_first and mode != 'ordered':
        sys.exit('flexibility levels (L<k>_first_groups) need mode ordered')
    if has_first:
        for k in level_ids:
            for g_, w_ in first_w[k].items():
                if not w_:
                    continue
                y = m.NewBoolVar(f'first_{k}_{g_}')
                lvl_terms[k].append(int(round(w_)) * y)     # the level runs even at 0 (red team RT-06)
                recs = first_of[k][g_]
                if any(i not in mset for i in recs):
                    m.Add(y == 0)       # a record that can't move never clears
                    continue
                for i in recs:          # cleared: moved while kept, or released
                    m.AddBoolOr([mv[i]] + [x.Not() for x in on(i)]).OnlyEnforceIf(y)
                radars = {grp[i] for i in recs}
                for (p_, q_, clr, extra) in flex_pairs:
                    if grp[q_] in radars and grp[p_] != grp[q_]:
                        # no rule p -> q: p doesn't move, q doesn't move, or q clears p's current.
                        # A margin pair binds whether or not its literal is set: the plan's
                        # waves order every met margin pair (red team RT-07).
                        m.AddBoolOr([mv[p_].Not(), mv[q_].Not(), clr]).OnlyEnforceIf([y] + on(p_) + on(q_))
    if any(w for k in level_ids for w in list(flex_cross[k].values()) + list(flex_waves[k].values())):
        if mode != 'ordered':
            sys.exit('flexibility levels (L<k>_w_cross, L<k>_w_waves) need mode ordered')
        if any(w for k in level_ids for w in flex_cross[k].values()) and 'xg_group' not in R[0]:
            sys.exit('L<k>_w_cross needs an xg_group column (for example the agency)')
        xg = {i: str(rec[i].get('xg_group') or '') for i in rec}
        for k in level_ids:
            # one Boolean per ordered pair of radars (red team RT-01): a rule
            # between two radars counts once, however many record pairs set it
            gu, gw = {}, collections.defaultdict(float)
            for (p_, q_, clr, extra) in flex_pairs:
                w = flex_cross[k][q_]
                if w and xg[p_] != xg[q_]:
                    key = (grp[p_], grp[q_])
                    if key not in gu:
                        gu[key] = m.NewBoolVar(f'xrule_{key[0]}_{key[1]}')
                    gw[key] = max(gw[key], w)
                    m.AddBoolOr([mv[p_].Not(), mv[q_].Not(), clr, gu[key]] + [x.Not() for x in extra]).OnlyEnforceIf(on(p_) + on(q_))
            for key, u in gu.items():
                lvl_terms[k].append(-int(round(gw[key])) * u)
            wg = collections.defaultdict(float)
            for i in mover:
                if flex_waves[k][i]:
                    wg[grp[i]] = max(wg[grp[i]], flex_waves[k][i])
            if wg:
                W = m.NewIntVar(0, len(spos), f'waves_{k}')
                for g in wg:
                    m.Add(W >= spos[g] + 1).OnlyEnforceIf(gmv[g])
                lvl_terms[k].append(-int(round(max(wg.values()))) * W)

    def order_from(sf, smv, smet=None):
        moved = [i for i in mover if smv[i]]
        G = sorted(set(grp[i] for i in moved))
        succ = collections.defaultdict(set)
        indeg = {g: 0 for g in G}
        pairs = list(req.items())
        if smet:
            pairs += [((a, b), sm) for k, (a, b, sm, ws, lv) in enumerate(soft) if smet[k]]
        for (x, y), r in pairs:
            if x in mset and y in mset and smv[x] and smv[y] and grp[x] != grp[y]:
                if abs(sf[y] - cur[x]) < r and grp[y] not in succ[grp[x]]:
                    succ[grp[x]].add(grp[y]); indeg[grp[y]] += 1
                if abs(sf[x] - cur[y]) < r and grp[x] not in succ[grp[y]]:
                    succ[grp[y]].add(grp[x]); indeg[grp[x]] += 1
        gstep = {g: min(step[i] for i in moved if grp[i] == g) for g in G}
        gcur = {g: max(cur[i] for i in moved if grp[i] == g) for g in G}
        deg = dict(indeg)
        ready = [g for g in G if deg[g] == 0]
        order = []
        while ready:
            ready.sort(key=lambda g: (gstep[g], -gcur[g], g))
            g = ready.pop(0)
            order.append(g)
            for h in succ[g]:
                deg[h] -= 1
                if deg[h] == 0:
                    ready.append(h)
        if len(order) == len(G):
            return order, None
        rest = set(G) - set(order)
        pred = collections.defaultdict(list)
        for g in rest:
            for h in succ[g]:
                if h in rest:
                    pred[h].append(g)
        path = [next(iter(rest))]
        seen = {path[0]: 0}
        while True:
            p = pred[path[-1]][0]
            if p in seen:
                return order, list(reversed(path[seen[p]:]))
            seen[p] = len(path)
            path.append(p)

    t0 = time.time()
    work = {'used': 0.0, 'wall': False}       # work spent by the current solve_loop call
    wall_flag = {'capped': False}              # any solve stopped by the wall cap under --dtime
    state = {'cuts': 0, 'rel': {}, 'met': []}
    bstate = {'prefix': True, 'lits': [], 'applied': []}

    def add_bound(g, expr):
        """Bound goal g from the looser problem while every goal so far matched it."""
        if not bstate['prefix'] or g not in bounds or isinstance(expr, (int, float)):
            return
        lit = m.NewBoolVar(f'bound_{g}')
        m.Add(expr <= math.floor(bounds[g][0] + 1e-9)).OnlyEnforceIf(lit)
        # lit is fixed by a constraint, not a solver assumption: assumptions
        # turn off presolve and run on one thread (a nested stage A took
        # over 7 minutes at 100% CPU against 2 minutes without bounds).
        # The fixing constraint's domain is relaxed to [0, 1] to re-solve
        # without the bounds.
        bstate['lits'].append(len(m.Proto().constraints))
        m.Add(lit == 1)
        bstate['applied'].append(g)

    def set_bounds_on(on):
        for ix in bstate['lits']:
            ct = m.Proto().constraints[ix].linear
            if len(ct.vars) != 1 or len(ct.domain) != 2:
                sys.exit('internal: a bound fixing constraint is not a one-variable linear constraint')
            ct.domain[0] = 1 if on else 0    # domain [lo, hi]: [1, 1] on, [0, 1] off

    def after_goal(g, val):
        if g not in bounds or val is None or abs(val - bounds[g][1]) > 0.5:
            bstate['prefix'] = False

    def new_solver(t_start):
        s = cp_model.CpSolver()
        s.parameters.max_time_in_seconds = max(1.0, seconds - (time.time() - t_start))
        if dtime > 0:
            # the cycle-cut rounds of one call share its work budget
            s.parameters.max_deterministic_time = max(1e-3, dtime - work['used'])
        s.parameters.num_search_workers = workers
        if seed >= 0:
            s.parameters.random_seed = seed
        return s

    def note_solve(s, st, t_start):
        work['used'] += s.response_proto.deterministic_time
        if st not in (cp_model.OPTIMAL, cp_model.INFEASIBLE) and dtime > 0:
            # stopped early: by the work budget, unless less work than the
            # budget was spent, so the wall cap came first (red team RT-04)
            if work['used'] < dtime - 1e-6:
                work['wall'] = True
                wall_flag['capped'] = True

    def solve_loop(t_start=None, keep_on_fail=False):
        """Solve; in sequenced mode add cycle cuts until the order is acyclic.
        keep_on_fail: return None instead of exiting when no plan is found."""
        t_start = t0 if t_start is None else t_start
        work['used'], work['wall'] = 0.0, False
        cyc = None
        for _ in range(max_rounds):
            s = new_solver(t_start)
            st = s.Solve(m)
            note_solve(s, st, t_start)
            if st == cp_model.INFEASIBLE and bstate['lits']:
                # infeasible under the bounds: solve again without them
                set_bounds_on(False)
                s2 = new_solver(t_start)
                st2 = s2.Solve(m)
                note_solve(s2, st2, t_start)
                if st2 in (cp_model.OPTIMAL, cp_model.FEASIBLE):
                    sys.exit(f'a bound from the looser problem contradicts this problem (goals {bstate["applied"]}): '
                             'the problems are not nested')
                set_bounds_on(True)
                if st2 != cp_model.INFEASIBLE:
                    # infeasible only under the bounds; without them no answer in
                    # the time left: report that status, never INFEASIBLE (red team RT-01)
                    s, st = s2, st2
            if st not in (cp_model.OPTIMAL, cp_model.FEASIBLE) and keep_on_fail:
                return None, st
            if st not in (cp_model.OPTIMAL, cp_model.FEASIBLE):
                json.dump({'status': s.StatusName(st), 'cuts': state['cuts'], 'seconds': time.time() - t0, 'mode': mode,
                           'workers': workers, 'seed': seed, 'dtime': dtime, 'wall_capped': wall_flag['capped'],
                           'work': work['used']},
                          open(status_f, 'w'))
                sys.exit(f'no plan: {s.StatusName(st)}')
            sf = {i: s.Value(f[i]) for i in mover}
            srel = {i: i in act and not s.Value(act[i]) for i in mover}
            smv = {i: bool(s.Value(mv[i])) and not srel[i] for i in mover}
            state['rel'] = srel
            state['met'] = [bool(s.Value(u)) for u in soft_lit]
            state['sol'] = list(s.response_proto.solution)
            if mode == 'any':
                return s, st, sf, smv, [], None
            order, cyc = order_from(sf, smv, state['met'])
            if cyc is None:
                return s, st, sf, smv, order, None
            lits = []
            for gx, gy in zip(cyc, cyc[1:] + cyc[:1]):
                for (x, y), r in req.items():
                    for p_, q_ in ((x, y), (y, x)):
                        # only moved, kept records make edges (as in order_from);
                        # a released record's literal is already true and
                        # would leave the plan in place
                        if (grp[p_] == gx and grp[q_] == gy and p_ in mset and q_ in mset and smv[p_] and smv[q_]
                                and abs(sf[q_] - cur[p_]) < r):
                            a, b = clear_limits(cur[p_], r)
                            hi = m.NewBoolVar(''); lo = m.NewBoolVar('')
                            m.Add(f[q_] >= b).OnlyEnforceIf(hi)
                            m.Add(f[q_] <= a).OnlyEnforceIf(lo)
                            lits += [hi, lo] + [act[k].Not() for k in (p_, q_) if k in act]
            lits += [gmv[g].Not() for g in cyc]
            m.AddBoolOr(lits)
            state['cuts'] += 1
            set_hints(sf, smv)
        return s, st, sf, smv, order, cyc

    def level_stop(st):
        if st == cp_model.OPTIMAL:
            return 'optimal'
        if work['wall'] or dtime <= 0:
            return 'wall_limit'
        return 'work_limit'

    def set_hints(sf, smv, full=False):
        """Start the next solve from the last plan. full: hint every variable
        of the last solution, which still meets every row when only a goal is
        added, so a level starts with a plan in hand (red team 2026-12-25
        F1: with the frequencies alone, a level could run out of time
        without a plan, and every later level was skipped)."""
        m.ClearHints()
        if full:
            hint = m.Proto().solution_hint
            for ix, val in enumerate(state['sol']):
                hint.vars.append(ix)
                hint.values.append(val)
            return
        for i in mover:
            m.AddHint(f[i], sf[i])
        for i in act:
            m.AddHint(act[i], 0 if state['rel'][i] else 1)
        for g in gmv:
            m.AddHint(gmv[g], int(any(smv[i] for i in mover if grp[i] == g)))

    fix_ix, held_last = None, None
    if hold_f:
        # The given plan, switched on by a literal that a constraint fixes to
        # true; the constraint's domain flips to [0, 0] to free the plan
        # (as set_bounds_on does; a solver assumption would turn off presolve).
        P = {r['record_id']: r for r in csv.DictReader(open(hold_f))}
        bad = [i for i in mover if i not in P or num(P[i].get('moved')) is None]
        if bad:
            sys.exit('the hold plan has no row for movers: ' + ', '.join(bad))
        fx = m.NewBoolVar('hold')
        for g in gmv:
            kept_g = [i for i in mover if grp[i] == g and not num(P[i].get('released'))]
            if kept_g:                     # a radar with every record released is free (must_move)
                m.Add(gmv[g] == int(any(num(P[i]['moved']) for i in kept_g))).OnlyEnforceIf(fx)
        for i in mover:
            rel_i = bool(num(P[i].get('released')))
            if rel_i and i not in act:
                sys.exit(f"the hold plan releases a record that isn't optional: {i}")
            if i in act:
                m.Add(act[i] == int(not rel_i)).OnlyEnforceIf(fx)
            if num(P[i]['moved']) and not rel_i:
                v = num(P[i]['new_freq_mhz'])
                if v is None or v != int(v):
                    sys.exit(f'the hold plan needs a whole new_freq_mhz for a moved record: {i}')
                m.Add(f[i] == int(v)).OnlyEnforceIf(fx)
        fix_ix = len(m.Proto().constraints)
        m.Add(fx == 1)
        s0 = new_solver(t0)
        st0 = s0.Solve(m)
        if st0 not in (cp_model.OPTIMAL, cp_model.FEASIBLE):
            sys.exit("the hold plan isn't a plan of this problem" if st0 == cp_model.INFEASIBLE
                     else f'the hold plan could not be checked in time ({s0.StatusName(st0)})')

    add_bound(1, obj1)
    s, st, sf, smv, order, cyc = solve_loop()
    st_first = st
    obj1_val, obj1_bound, obj2_val, obj2_bound = s.ObjectiveValue(), s.BestObjectiveBound(), None, None
    if terms2 and terms and cyc is None:
        # hold the first goal at its best value, then maximize the second
        m.Add(obj1 >= int(round(obj1_val)))
        m.Maximize(sum(terms2))
        set_hints(sf, smv, full=True)
        after_goal(1, obj1_val)
        add_bound(2, sum(terms2))
        s, st, sf, smv, order, cyc = solve_loop()
        obj2_val, obj2_bound = s.ObjectiveValue(), s.BestObjectiveBound()
        after_goal(2, obj2_val)
    elif terms:
        after_goal(1, obj1_val) if 1 in bounds else None
    level_out = []
    held = []                                   # (terms, value) of the goals above
    if terms:
        held.append((obj1, obj1_val))
    if terms2 and obj2_val is not None:
        held.append((sum(terms2), obj2_val))
    weakest = weaker_status(st_first, st)
    last_k = max((k for k in lvl_terms if lvl_terms[k]), default=None)
    if hold_f and last_k is None:
        sys.exit('--hold-from needs a goal level to solve')
    for k in sorted(lvl_terms):
        if not lvl_terms[k] or cyc is not None:
            continue
        for tt, vv in held:
            m.Add(tt >= int(round(vv)))
        m.Maximize(sum(lvl_terms[k]))
        set_hints(sf, smv, full=True)
        if hold_f and k == last_k:
            s0 = new_solver(time.time())
            if s0.Solve(m) in (cp_model.OPTIMAL, cp_model.FEASIBLE):
                # the last goal in the given plan: start there, never worse
                held_last = s0.ObjectiveValue()
                m.Add(sum(lvl_terms[k]) >= int(round(held_last)))
                state['sol'] = list(s0.response_proto.solution)
                set_hints(sf, smv, full=True)
            ct = m.Proto().constraints[fix_ix].linear
            if len(ct.vars) != 1 or len(ct.domain) != 2:
                sys.exit('internal: the hold constraint is not a one-variable linear constraint')
            ct.domain[0], ct.domain[1] = 0, 0                 # free the plan
            hint = m.Proto().solution_hint
            for q in range(len(hint.vars)):
                if hint.vars[q] == fx.Index():
                    hint.values[q] = 0
        add_bound(k, sum(lvl_terms[k]))
        saved = (dict(state['rel']), list(state['met']))
        t_lv = time.time()
        res = solve_loop(time.time(), keep_on_fail=True)
        if res[0] is None:
            bstate['prefix'] = False
            level_out.append({'level': k, 'status': status_name(res[1]), 'objective': None, 'bound': None,
                              'work': work['used'], 'stopped_by': level_stop(res[1]), 'seconds': time.time() - t_lv})
            weakest = cp_model.FEASIBLE if weakest == cp_model.OPTIMAL else weakest
            state['rel'], state['met'] = saved
            break
        s2, st2, sf2, smv2, order2, cyc2 = res
        if cyc2 is not None:
            level_out.append({'level': k, 'status': 'CYCLE_LEFT', 'objective': None, 'bound': None,
                              'work': work['used'], 'stopped_by': 'cycle_left', 'seconds': time.time() - t_lv})
            weakest = cp_model.FEASIBLE if weakest == cp_model.OPTIMAL else weakest
            state['rel'], state['met'] = saved
            break
        s, st, sf, smv, order, cyc = res
        is_held = bool(hold_f) and k != last_k
        level_out.append({'level': k, 'status': 'HELD' if is_held and st == cp_model.OPTIMAL else s.StatusName(st), 'objective': s.ObjectiveValue(),
                          'bound': None if is_held else s.BestObjectiveBound(),
                          'work': work['used'], 'stopped_by': level_stop(st), 'seconds': time.time() - t_lv})
        held.append((sum(lvl_terms[k]), s.ObjectiveValue()))
        after_goal(k, s.ObjectiveValue())
        weakest = weaker_status(weakest, st)
    cuts = state['cuts']
    if mode != 'any' and cyc is not None:
        json.dump({'status': 'CYCLE_LEFT', 'cuts': cuts, 'seconds': time.time() - t0, 'mode': mode,
                   'workers': workers, 'seed': seed, 'dtime': dtime, 'wall_capped': wall_flag['capped']}, open(status_f, 'w'))
        sys.exit(f'switch order still has a cycle after {cuts} cuts')
    pos = {g: k + 1 for k, g in enumerate(order)}
    with open(out_f, 'w', newline='') as fh:
        w = csv.writer(fh)
        w.writerow(['record_id', 'moved', 'new_freq_mhz', 'switch_seq', 'released'])
        srel = state['rel']
        for i in ids:
            if i in mset and smv[i]:
                w.writerow([i, 1, sf[i], pos.get(grp[i], '') if mode != 'any' else '', 0])
            else:
                w.writerow([i, 0, repr(cur[i]), '', int(bool(srel.get(i, False)))])
    # the weakest of the solves (red team RT-03)
    json.dump({'status': s.StatusName(weakest), 'status_first': 'HELD' if hold_f else s.StatusName(st_first),
               'objective': obj1_val, 'bound': obj1_bound,
               'objective2': obj2_val, 'bound2': obj2_bound, 'levels': level_out, 'held_last': held_last,
               'soft_met': sum(state.get('met', [])), 'soft_pairs': len(soft), 'bounds_applied': bstate['applied'],
               'cuts': cuts, 'seconds': time.time() - t0, 'mode': mode,
               'workers': workers, 'seed': seed, 'dtime': dtime, 'wall_capped': wall_flag['capped']},
              open(status_f, 'w'))


def status_name(st):
    """Solver status by name, for a status with no solver at hand."""
    return cp_model.CpSolver().StatusName(st)


if __name__ == '__main__':
    main()
