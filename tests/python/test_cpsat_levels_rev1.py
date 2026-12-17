"""Tests for the extra goal levels (L<k>_ columns) and soft pair rows of
python/cpsat_assign_rev1.py. Run: python3 tests/python/test_cpsat_levels_rev1.py
Made-up records only. Expected values are worked out by hand in comments."""
import csv, json, os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
SOLVER = os.path.join(HERE, '..', '..', 'python', 'cpsat_assign_rev1.py')


def run(records, rows, mode='ordered', soft=None, seconds=20, bounds=None, fail=False):
    d = tempfile.mkdtemp()
    cols = sorted({k for r in records for k in r})
    rf, ef, of, sf = (os.path.join(d, n) for n in ('r.csv', 'e.csv', 'o.csv', 's.json'))
    with open(rf, 'w', newline='') as fh:
        w = csv.DictWriter(fh, cols, restval='NaN'); w.writeheader(); w.writerows(records)
    with open(ef, 'w', newline='') as fh:
        w = csv.writer(fh); w.writerow(['a', 'b', 'required_mhz']); w.writerows(rows)
    args = [sys.executable, SOLVER, rf, ef, of, sf, mode, str(seconds), '1', '50']
    if soft is not None:
        pf = os.path.join(d, 'p.csv')
        with open(pf, 'w', newline='') as fh:
            w = csv.writer(fh); w.writerow(['a', 'b', 'soft_mhz', 'w_soft', 'level']); w.writerows(soft)
        args.append(pf)
    if bounds is not None:
        if soft is None:
            args.append('')
        bf = os.path.join(d, 'b.csv')
        with open(bf, 'w', newline='') as fh:
            w = csv.writer(fh); w.writerow(['goal', 'upper', 'ref']); w.writerows(bounds)
        args.append(bf)
    p = subprocess.run(args, capture_output=True, text=True)
    if fail:
        assert p.returncode != 0, 'expected a failure'
        return p.stderr, None
    assert p.returncode == 0, p.stderr
    out = {r['record_id']: r for r in csv.DictReader(open(of))}
    return out, json.load(open(sf))


def rec(i, g, step, cur, lo, hi, **kw):
    r = dict(record_id=i, group=g, step=step, current_freq_mhz=cur, cand_lo_mhz=lo, cand_hi_mhz=hi, w_move=0)
    r.update(kw); return r


def freq(out, i):
    return float(out[i]['new_freq_mhz'])


def test_level_below_profile():
    # Two ATC records, 10 MHz apart, range 2800-2830, must move.
    # Profile thresholds 2810;2820 weights 1000;1: best is both >= 2820
    # (2820 and 2830): counts 0 and 0.
    R = [rec('a', 'A', 1, 2750, 2800, 2830, must_move=1, L3_below_mhz='2810;2820', L3_w_below='1000;1'),
         rec('b', 'B', 1, 2760, 2800, 2830, must_move=1, L3_below_mhz='2810;2820', L3_w_below='1000;1')]
    out, st = run(R, [('a', 'b', 10)])
    assert sorted([freq(out, 'a'), freq(out, 'b')]) == [2820, 2830], out
    assert st['levels'][0]['level'] == 3 and st['levels'][0]['objective'] == 0, st


def test_staying_record_counts_at_current():
    # A record that can move only to 2805 or stay at 2812 (current) with
    # w_move 0: below 2810 costs 5; staying (2812) costs 0, so it stays.
    R = [rec('a', 'A', 1, 2812, 2805, 2805, L3_below_mhz='2810', L3_w_below='5')]
    out, st = run(R, [])
    assert out['a']['moved'] == '0', out
    assert st['levels'][0]['objective'] == 0, st


def test_level_short_clear():
    # Record n must clear 2900+30 = 2930 (short weight 1 per MHz) but its
    # range tops at 2920: shortfall 10 MHz; objective -10.
    R = [rec('n', 'N', 1, 2950, 2900, 2920, must_move=1, L3_short_mhz='2930', L3_w_short='1')]
    out, st = run(R, [])
    assert freq(out, 'n') == 2920, out
    assert st['levels'][0]['objective'] == -10, st


def test_levels_never_cost_goal1():
    # Core record c (w_move 1000) can only reach 2800 MHz; a level that
    # penalizes below 2810 must not stop it moving.
    R = [rec('c', 'C', 1, 2750, 2800, 2800, w_move=1000, L3_below_mhz='2810', L3_w_below='1000000')]
    out, st = run(R, [])
    assert out['c']['moved'] == '1' and st['objective'] == 1000, (out, st)


def test_level_order():
    # Level 3 wants a >= 2820, level 4 wants a <= 2810 (over 2810 per MHz):
    # level 3 wins: a = 2820, level 4 objective -10.
    R = [rec('a', 'A', 1, 2750, 2800, 2830, must_move=1, L3_below_mhz='2820', L3_w_below='1',
             L4_over_mhz='2810', L4_w_over='1')]
    out, st = run(R, [])
    assert freq(out, 'a') == 2820, out
    assert [l['objective'] for l in st['levels']] == [0, -10], st


def test_soft_pair_end_and_switch():
    # x moves (core), y may move (w_move 0). Soft pair 1 MHz in the final
    # plan and switch order. Fixed record z at 2830 needs 30 MHz from x, so
    # x's range 2800-2800 only. y stays at 2800 today: x at 2800 would
    # share y's channel; the soft pair moves y (to 2801-2810) and y
    # switches first (y's new frequency must clear x's current 2750: yes).
    R = [rec('x', 'X', 1, 2750, 2800, 2800, w_move=1000),
         rec('y', 'Y', 1, 2800, 2801, 2810),
         dict(record_id='z', group='Z', step=0, current_freq_mhz=2830, cand_lo_mhz='NaN', cand_hi_mhz='NaN', w_move=0)]
    out, st = run(R, [('x', 'z', 30)], soft=[('x', 'y', 1, 1, 3)])
    assert out['x']['moved'] == '1' and out['y']['moved'] == '1', out
    assert int(out['y']['switch_seq']) < int(out['x']['switch_seq']), out
    assert st['levels'][0]['objective'] == 1, st


def test_soft_pair_switch_order_blocks():
    # Same as above but y's range is 2795-2795 and y's current is 2800:
    # x (new 2800) is on y's current channel until y switches, so y must
    # switch first; y's new 2795 is 45 MHz from x's current 2750: fine.
    # Then end gap 5 MHz: met (objective 1).
    R = [rec('x', 'X', 1, 2750, 2800, 2800, w_move=1000),
         rec('y', 'Y', 1, 2800, 2795, 2795)]
    out, st = run(R, [], soft=[('x', 'y', 1, 1, 3)])
    assert out['y']['moved'] == '1' and int(out['y']['switch_seq']) < int(out['x']['switch_seq']), out


def test_soft_pair_unmet_keeps_plan():
    # Soft pair can't be met (both fixed on one channel... x must move to
    # 2800 and y is fixed at 2800): plan still written, objective 0.
    R = [rec('x', 'X', 1, 2750, 2800, 2800, w_move=1000),
         dict(record_id='y', group='Y', step=0, current_freq_mhz=2800, cand_lo_mhz='NaN', cand_hi_mhz='NaN', w_move=0)]
    out, st = run(R, [], soft=[('x', 'y', 1, 1, 3)])
    assert out['x']['moved'] == '1' and st['levels'][0]['objective'] == 0, (out, st)


def test_soft_any_step_exception():
    # Mode any: x (step 2) moves to 2800 next to y's current 2800; y (step 1)
    # has finished its step, so its current frequency no longer binds x (hard
    # rule exception). y moves to 2850. Soft pair met at the end (50 MHz apart).
    R = [rec('x', 'X', 2, 2750, 2800, 2800, w_move=1000), rec('y', 'Y', 1, 2800, 2850, 2850, w_move=1000)]
    out, st = run(R, [], mode='any', soft=[('x', 'y', 1, 1, 3)])
    assert out['x']['moved'] == '1' and out['y']['moved'] == '1' and st['levels'][0]['objective'] == 1, (out, st)


def test_soft_same_group_both_stay_unmet():
    # Two records of one radar 0.5 MHz apart that both stay: a 1 MHz soft pair
    # is not met (objective 0).
    R = [rec('a', 'G', 1, 2800, 2805, 2805, L3_w_move='-5'), rec('b', 'G', 1, 2800.5, 2810, 2810, L3_w_move='-5')]
    out, st = run(R, [], soft=[('a', 'b', 1, 1, 4)])
    lv = {l['level']: l['objective'] for l in st['levels']}
    assert out['a']['moved'] == '0' or lv[4] == 1, (out, st)
    if out['a']['moved'] == '0':
        assert lv[4] == 0, st


def test_short_half_mhz_rounds_up():
    # A staying record at 2875.5 MHz short of 2900: 24.5 MHz, weight 1 counts
    # as 25 (rounded up); at 2876.5: 23.5 counts as 24. Objectives -25, -24.
    for c, want in ((2875.5, -25), (2876.5, -24)):
        R = [rec('a', 'A', 1, c, 2700, 2700, L3_short_mhz='2900', L3_w_short='1', L3_w_move='-1000')]
        out, st = run(R, [])
        assert out['a']['moved'] == '0' and st['levels'][0]['objective'] == want, (c, st)


def test_soft_phased_higher_step_skips_lower_current():
    # Mode phased: y (step 1) switches before x (step 2). y moves 2850 ->
    # 2800 (clears x's current 2700). x moves 2700 -> 2850, y's old channel,
    # after y has switched: allowed. End gap 50 MHz: met, objective 1.
    R = [rec('x', 'X', 2, 2700, 2850, 2850, w_move=1000, must_move=1),
         rec('y', 'Y', 1, 2850, 2800, 2800, w_move=1000, must_move=1)]
    out, st = run(R, [], mode='phased', soft=[('x', 'y', 1, 1, 3)])
    assert out['x']['moved'] == '1' and out['y']['moved'] == '1', out
    assert st['levels'][0]['objective'] == 1, st


def test_soft_phased_lower_step_clears_higher_current():
    # Mode phased: y (step 1) moves to 2800, x's current channel, while x
    # (step 2) is still on it: not met during the switch, objective 0.
    R = [rec('x', 'X', 2, 2800, 2850, 2850, w_move=1000, must_move=1),
         rec('y', 'Y', 1, 2700, 2800, 2800, w_move=1000, must_move=1)]
    out, st = run(R, [], mode='phased', soft=[('x', 'y', 1, 1, 3)])
    assert out['x']['moved'] == '1' and out['y']['moved'] == '1', out
    assert st['levels'][0]['objective'] == 0, st


def test_soft_phased_same_step_needs_both_clear():
    # Mode phased, both in step 1: x 2800 -> 2810 lands on y's current 2810
    # and y 2810 -> 2830. Inside one step the soft rule asks each new
    # frequency to clear the other's current (no order is planned for soft
    # pairs), so the pair is not met: objective 0. The hard plan stands.
    R = [rec('x', 'X', 1, 2800, 2810, 2810, w_move=1000, must_move=1),
         rec('y', 'Y', 1, 2810, 2830, 2830, w_move=1000, must_move=1)]
    out, st = run(R, [], mode='phased', soft=[('x', 'y', 1, 1, 3)])
    assert out['x']['moved'] == '1' and out['y']['moved'] == '1', out
    assert st['levels'][0]['objective'] == 0, st


def test_status_name_for_a_failed_level():
    # A level that finds no plan in its time (UNKNOWN) is reported by name;
    # CpSolverStatus.Name isn't in ortools 9.15.
    import importlib.util
    from ortools.sat.python import cp_model
    spec = importlib.util.spec_from_file_location('cps', SOLVER)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    assert mod.status_name(cp_model.UNKNOWN) == 'UNKNOWN'
    assert mod.status_name(cp_model.OPTIMAL) == 'OPTIMAL'


LEVELS = [rec('a', 'A', 1, 2750, 2800, 2830, must_move=1, L3_below_mhz='2820', L3_w_below='1',
              L4_over_mhz='2810', L4_w_over='1')]


def test_bounds_from_a_looser_problem_keep_the_answer():
    # test_level_order's problem: levels 3 and 4 reach 0 and -10. Bounds
    # equal to those values (from a looser problem) are valid: same
    # answer, both applied.
    out, st = run(LEVELS, [], bounds=[(3, 0, 0), (4, -10, -10)])
    assert freq(out, 'a') == 2820, out
    assert [l['objective'] for l in st['levels']] == [0, -10], st
    assert st['bounds_applied'] == [3, 4], st


def test_bound_no_plan_can_meet_stops():
    # Level 4 runs from -20 (a at 2830) to -10 (a at 2820) once level 3 holds
    # a at 2820 or above. An upper bound of -1000 can't come from a looser
    # problem: infeasible under the bound, feasible without it, so the run
    # stops. (A wrong bound between -20 and -10 would cap the answer without
    # an error; the MATLAB nesting check is what keeps such bounds out.)
    err, _ = run(LEVELS, [], bounds=[(3, 0, 0), (4, -1000, -10)], fail=True)
    assert 'contradicts' in err, err


def test_bounds_stop_when_a_goal_differs():
    # Level 3 ends at 0, the looser problem's value was 5 (bound 5, valid),
    # so the problems differ above level 4 and level 4's bound (-20, wrong
    # for this problem) isn't applied: the run solves; only level 3 applied.
    out, st = run(LEVELS, [], bounds=[(3, 5, 5), (4, -20, -20)])
    assert [l['objective'] for l in st['levels']] == [0, -10], st
    assert st['bounds_applied'] == [3], st


def test_infeasible_with_bounds_is_still_infeasible():
    # a must move into 2800-2830 but z at 2815 needs 100 MHz: no plan with
    # or without the bound, so the run stops with "no plan: INFEASIBLE",
    # not "contradicts".
    R = LEVELS + [dict(record_id='z', group='Z', step=0, current_freq_mhz=2815, cand_lo_mhz='NaN', cand_hi_mhz='NaN', w_move=0)]
    err, _ = run(R, [('a', 'z', 100)], bounds=[(3, 0, 0)], fail=True)
    assert 'no plan: INFEASIBLE' in err and 'contradicts' not in err, err



def test_wrong_bound_with_no_time_left_is_not_infeasible():
    # Red team 2026-12-17 RT-01. 200 movers with a planted plan meeting every
    # row (feasible), 1 s, and a wrong goal 1 bound (n-1; every plan scores n).
    # By hand: infeasible with the bound; the re-solve without it may not
    # finish in the time left. The run must not report INFEASIBLE (scenarios
    # would cache it and imply it to tighter ones): either "contradicts" or a
    # no-plan status that isn't INFEASIBLE.
    import random
    rng = random.Random(7)
    n = 200
    R = [dict(record_id='r%d' % k, group='G%d' % k, step=1, current_freq_mhz=200, cand_lo_mhz=0, cand_hi_mhz=60,
              w_move=1, must_move=1) for k in range(n)]
    P = [rng.randint(0, 60) for _ in range(n)]
    E = [('r%d' % a, 'r%d' % b, r) for a in range(n) for b in range(a + 1, n)
         for r in [rng.choice([2, 3, 4, 5, 6])] if rng.random() < 0.3 and abs(P[a] - P[b]) >= r]
    err, _ = run(R, E, mode='any', seconds=1, bounds=[(1, n - 1, n - 1)], fail=True)
    assert 'contradicts' in err or ('INFEASIBLE' not in err), err[-300:]


# Flexibility levels (Nick, December 17, 2026): fewest rules across agencies,
# then fewest switch waves. n (NOAA) moves 2850 -> 2990 (fixed); a (FAA)
# must move from 2750 into its range; row a-n 10 MHz. a's new frequency
# within 10 of n's current 2850 (2841..2859) makes the rule n -> a.
def flex(a_lo, a_hi, n_agency='NOAA', **kw):
    return [rec('n', 'N', 1, 2850, 2990, 2990, must_move=1, xg_group=n_agency),
            rec('a', 'A', 1, 2750, a_lo, a_hi, must_move=1, xg_group='FAA', **kw)]


def test_cross_rule_level_avoids_a_cross_agency_rule():
    # a in 2840-2870 can clear (2840, or 2860 and up): level 3 is 0.
    out, st = run(flex(2840, 2870, L3_w_cross='1'), [('a', 'n', 10)])
    assert st['levels'][0]['objective'] == 0, st
    assert abs(freq(out, 'a') - 2850) >= 10, out


def test_cross_rule_level_counts_a_forced_rule():
    # a in 2845-2855 can't clear: one rule n -> a across agencies: -1.
    out, st = run(flex(2845, 2855, L3_w_cross='1'), [('a', 'n', 10)])
    assert st['levels'][0]['objective'] == -1, st


def test_cross_rule_level_ignores_same_agency():
    # n is FAA too: the forced rule doesn't cross agencies, so level 3 has
    # nothing to count and isn't solved (no level in the status).
    out, st = run(flex(2845, 2855, n_agency='FAA', L3_w_cross='1'), [('a', 'n', 10)])
    assert st['levels'] == [], st


def test_waves_level_fewest_waves():
    # Weight on both: W = number of waves. a can clear: 1 wave (-1).
    # a forced into 2845-2855: n before a, 2 waves (-2).
    R = flex(2840, 2870, L3_w_waves='1'); R[0]['L3_w_waves'] = '1'
    out, st = run(R, [('a', 'n', 10)])
    assert st['levels'][0]['objective'] == -1, st
    R = flex(2845, 2855, L3_w_waves='1'); R[0]['L3_w_waves'] = '1'
    out, st = run(R, [('a', 'n', 10)])
    assert st['levels'][0]['objective'] == -2, st


def test_flex_levels_need_ordered_mode():
    err, _ = run(flex(2840, 2870, L3_w_waves='1'), [('a', 'n', 10)], mode='any', fail=True)
    assert 'ordered' in err, err


def test_cross_level_without_xg_group_stops():
    # A cross-rule weight with no xg_group column would count nothing:
    # the run stops instead.
    R = flex(2845, 2855, L3_w_cross='1')
    for r in R:
        del r['xg_group']
    err, _ = run(R, [('a', 'n', 10)], fail=True)
    assert 'xg_group' in err, err


def test_cross_level_counts_radars_not_records():
    # Red team 2026-12-17 RT-01. Radar A has two records, both forced
    # within 10 MHz of n's current 2850 (ranges 2845-2855, 2846-2856): one
    # radar rule n -> A across agencies, so the level is -1 (not -2).
    R = [rec('n', 'N', 1, 2850, 2990, 2990, must_move=1, xg_group='NOAA'),
         rec('a1', 'A', 1, 2750, 2845, 2855, must_move=1, xg_group='FAA', L3_w_cross='1'),
         rec('a2', 'A', 1, 2760, 2846, 2856, must_move=1, xg_group='FAA', L3_w_cross='1')]
    out, st = run(R, [('a1', 'n', 10), ('a2', 'n', 10)])
    assert st['levels'][0]['objective'] == -1, st


def test_cross_level_counts_margin_rules():
    # Red team RT-02. No hard row; a soft (margin) row a-n 10 MHz at level 3
    # is met only with n switching first (a is forced within 10 of n's
    # current), which is a rule across agencies: level 4 is -1.
    R = flex(2845, 2855, L4_w_cross='1')
    out, st = run(R, [], soft=[('a', 'n', 10, 1, 3)])
    lv = {l['level']: l for l in st['levels']}
    assert lv[3]['objective'] == 1, st
    assert lv[4]['objective'] == -1, st

if __name__ == '__main__':
    fails = 0
    for k, v in list(globals().items()):
        if k.startswith('test_'):
            try:
                v(); print('PASS', k)
            except Exception as e:
                fails += 1; print('FAIL', k, str(e)[:300])
    sys.exit(1 if fails else 0)
