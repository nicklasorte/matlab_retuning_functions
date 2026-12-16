"""Frequency assignment with OR-Tools CP-SAT, called by cpsat_assign_rev1.m.

Usage: python3 cpsat_assign_rev1.py records.csv rows.csv out.csv status.json
       mode seconds workers max_rounds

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
  Second goal (optional; ranks plans tied on the first goal): w2_stay
  (credit when the record doesn't move), w2_freq (credit per MHz of the
  record's new frequency when it moves), w2_below with thr2_below_mhz
  (weight subtracted when it moves below that frequency), w2_above with
  thr2_at_or_above_mhz (weight subtracted when it moves to that frequency
  or higher), w2_over with thr2_over_mhz (weight subtracted per MHz of
  the new frequency above that frequency when it moves). When any is set, the first goal is solved, held at its best
  value, and the second goal is maximized (lexicographic). Weights are
  rounded to integers.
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
status.json (status, status_first, objective, bound, cuts, seconds, mode).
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
    rec_f, rows_f, out_f, status_f, mode = sys.argv[1:6]
    seconds, workers, max_rounds = float(sys.argv[6]), int(sys.argv[7]), int(sys.argv[8])
    if mode not in ('any', 'sequenced', 'phased', 'ordered'):
        sys.exit('mode must be any, sequenced, phased, or ordered')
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

    def clear_limits(c, r):
        return math.floor(c - r + 1e-9), math.ceil(c + r - 1e-9)

    def gap(r):  # two integer channels: |f - g| >= r  <=>  |f - g| >= ceil(r)
        return math.ceil(r - 1e-9)

    def allowed(i):
        lo, hi = int(float(rec[i]['cand_lo_mhz'])), int(float(rec[i]['cand_hi_mhz']))
        vals = set(range(lo, hi + 1))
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
            if mode == 'phased' and step[x] != step[y]:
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

    def order_from(sf, smv):
        moved = [i for i in mover if smv[i]]
        G = sorted(set(grp[i] for i in moved))
        succ = collections.defaultdict(set)
        indeg = {g: 0 for g in G}
        for (x, y), r in req.items():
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
    state = {'cuts': 0, 'rel': {}}

    def solve_loop():
        """Solve; in sequenced mode add cycle cuts until the order is acyclic."""
        cyc = None
        for _ in range(max_rounds):
            s = cp_model.CpSolver()
            s.parameters.max_time_in_seconds = max(1.0, seconds - (time.time() - t0))
            s.parameters.num_search_workers = workers
            st = s.Solve(m)
            if st not in (cp_model.OPTIMAL, cp_model.FEASIBLE):
                json.dump({'status': s.StatusName(st), 'cuts': state['cuts'], 'seconds': time.time() - t0, 'mode': mode},
                          open(status_f, 'w'))
                sys.exit(f'no plan: {s.StatusName(st)}')
            sf = {i: s.Value(f[i]) for i in mover}
            srel = {i: i in act and not s.Value(act[i]) for i in mover}
            smv = {i: bool(s.Value(mv[i])) and not srel[i] for i in mover}
            state['rel'] = srel
            if mode == 'any':
                return s, st, sf, smv, [], None
            order, cyc = order_from(sf, smv)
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

    def set_hints(sf, smv):
        m.ClearHints()
        for i in mover:
            m.AddHint(f[i], sf[i])
        for i in act:
            m.AddHint(act[i], 0 if state['rel'][i] else 1)
        for g in gmv:
            m.AddHint(gmv[g], int(any(smv[i] for i in mover if grp[i] == g)))

    s, st, sf, smv, order, cyc = solve_loop()
    st_first = st
    obj1_val, obj1_bound, obj2_val, obj2_bound = s.ObjectiveValue(), s.BestObjectiveBound(), None, None
    if terms2 and terms and cyc is None:
        # hold the first goal at its best value, then maximize the second
        m.Add(obj1 >= int(round(obj1_val)))
        m.Maximize(sum(terms2))
        set_hints(sf, smv)
        s, st, sf, smv, order, cyc = solve_loop()
        obj2_val, obj2_bound = s.ObjectiveValue(), s.BestObjectiveBound()
    cuts = state['cuts']
    if mode != 'any' and cyc is not None:
        json.dump({'status': 'CYCLE_LEFT', 'cuts': cuts, 'seconds': time.time() - t0, 'mode': mode}, open(status_f, 'w'))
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
    # the weaker of the two solves (red team RT-03)
    weakest = weaker_status(st_first, st)
    json.dump({'status': s.StatusName(weakest), 'status_first': s.StatusName(st_first),
               'objective': obj1_val, 'bound': obj1_bound,
               'objective2': obj2_val, 'bound2': obj2_bound,
               'cuts': cuts, 'seconds': time.time() - t0, 'mode': mode}, open(status_f, 'w'))


if __name__ == '__main__':
    main()
