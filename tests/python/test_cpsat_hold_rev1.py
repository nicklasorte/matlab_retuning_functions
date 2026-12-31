"""Tests for --hold-from (every goal but the last held at a plan's values)
and --steps-clear of python/cpsat_assign_rev1.py.
Run: python3 tests/python/test_cpsat_hold_rev1.py
Made-up records only. Expected values are worked out by hand in comments."""
import csv, json, os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
SOLVER = os.path.join(HERE, '..', '..', 'python', 'cpsat_assign_rev1.py')


def run(records, rows, mode='ordered', hold=None, soft=None, extra=(), fail=False):
    d = tempfile.mkdtemp()
    cols = sorted({k for r in records for k in r})
    rf, ef, of, sf, hf, pf = (os.path.join(d, n) for n in ('r.csv', 'e.csv', 'o.csv', 's.json', 'h.csv', 'p.csv'))
    with open(rf, 'w', newline='') as fh:
        w = csv.DictWriter(fh, cols, restval='NaN'); w.writeheader(); w.writerows(records)
    with open(ef, 'w', newline='') as fh:
        w = csv.writer(fh); w.writerow(['a', 'b', 'required_mhz']); w.writerows(rows)
    args = [sys.executable, SOLVER, rf, ef, of, sf, mode, '20', '1', '50']
    if soft:
        with open(pf, 'w', newline='') as fh:
            w = csv.writer(fh); w.writerow(['a', 'b', 'soft_mhz', 'w_soft', 'level']); w.writerows(soft)
        args.append(pf)
    if hold:
        with open(hf, 'w', newline='') as fh:
            w = csv.writer(fh); w.writerow(['record_id', 'moved', 'new_freq_mhz', 'released']); w.writerows(hold)
        args.append('--hold-from=' + hf)
    p = subprocess.run(args + list(extra), capture_output=True, text=True)
    if fail:
        assert p.returncode != 0, 'expected a failure'
        return p.stderr, None
    assert p.returncode == 0, p.stderr
    return {r['record_id']: r for r in csv.DictReader(open(of))}, json.load(open(sf))


def rec(i, g, step, cur, lo, hi, **kw):
    r = dict(record_id=i, group=g, step=step, current_freq_mhz=cur, cand_lo_mhz=lo, cand_hi_mhz=hi, w_move=100, must_move=1)
    r.update(kw); return r


def f(out, i):
    return float(out[i]['new_freq_mhz'])


# a: today 2700, may take 2800-2830. n: today 2810, may take 2900-2910.
# Row a-n 10 MHz: a within 10 of 2810 (2801-2819) waits for n (2 waves);
# a at 2800 or 2820-2830 doesn't (1 wave).
# Level 3: a not below 2805. Level 4: waves.
def two(**kw):
    return [rec('a', 'A', 2, 2700, 2800, 2830, L3_below_mhz='2805', L3_w_below='1', L4_w_waves='1'),
            rec('n', 'N', 1, 2810, 2900, 2910, L3_below_mhz='', L3_w_below='', L4_w_waves='1')]


ROWS = [('a', 'n', 10)]


def test_last_goal_improves_and_the_rest_hold():
    # Given plan: a 2806 (level 3: 0; 2 waves). Held at 0, the last goal
    # finds a at 2820-2830: 1 wave, level 3 still 0.
    out, st = run(two(), ROWS, hold=[('a', 1, 2806, 0), ('n', 1, 2905, 0)])
    lv = {l['level']: l for l in st['levels']}
    assert lv[3]['status'] == 'HELD' and lv[3]['objective'] == 0, st
    assert lv[4]['objective'] == -1 and lv[4]['status'] == 'OPTIMAL', st
    assert f(out, 'a') >= 2820, out
    assert st['held_last'] == -2, st         # the given plan's 2 waves
    assert st['objective'] == 200 and st['status'] == 'OPTIMAL', st


def test_a_poorer_plan_is_held_at_its_own_value():
    # Given plan: a 2800 (level 3: -1). The hold is at least -1, not the
    # best (0): the reported held value is the plan's.
    _, st = run(two(), ROWS, hold=[('a', 1, 2800, 0), ('n', 1, 2905, 0)])
    lv = {l['level']: l for l in st['levels']}
    assert lv[3]['objective'] == -1 and lv[4]['objective'] == -1, st


def test_hold_soft_pairs():
    # Soft pair a-b 5 MHz at level 3 is met in the given plan (2806, 2811):
    # held at 1. Level 4 waves: a and b both free of n's 2810 (2820-2830).
    R = two() + [rec('b', 'B', 2, 2701, 2800, 2830, L3_below_mhz='', L3_w_below='', L4_w_waves='1')]
    for r in R:
        r.pop('L3_below_mhz'); r.pop('L3_w_below')
    out, st = run(R, ROWS + [('b', 'n', 10)], soft=[('a', 'b', 5, 1, 3)],
                  hold=[('a', 1, 2806, 0), ('n', 1, 2905, 0), ('b', 1, 2811, 0)])
    lv = {l['level']: l for l in st['levels']}
    assert lv[3]['objective'] == 1 and lv[4]['objective'] == -1, st
    assert abs(f(out, 'a') - f(out, 'b')) >= 5, out


def test_a_plan_that_breaks_a_row_stops():
    # a 2830 and n 2835 is outside n's range: no such plan.
    err, _ = run(two(), ROWS, hold=[('a', 1, 2830, 0), ('n', 1, 2835, 0)], fail=True)
    assert 'hold' in err, err


def test_hold_file_must_cover_the_movers():
    err, _ = run(two(), ROWS, hold=[('a', 1, 2806, 0)], fail=True)
    assert 'hold' in err and 'n' in err, err


def test_released_records_are_held():
    # b2 is optional and released in the plan; w_keep would earn 5 more, but
    # the first goal is held at the plan's value (at least), so the last
    # goal decides. First goal of the plan: a 100, n 100, b2 cleared 100.
    R = two() + [rec('b2', 'B', 2, 2702, 2800, 2830, w_keep=5, must_move=0, L4_w_waves='1')]
    _, st = run(R, ROWS + [('b2', 'n', 10)], hold=[('a', 1, 2820, 0), ('n', 1, 2905, 0), ('b2', 0, 2702, 1)])
    assert st['objective'] == 300, st


def test_released_state_stays_released():
    # b2 (w_keep 5) is released in the plan, so the first goal's held value
    # is a 100 + n 100 + b2 cleared 100 = 300 and level 3 (weight on a move
    # of b2, which only a kept record earns) is held at 0. Were b2 free
    # during the hold, the solver would keep and move it: 305 and 1.
    R = two() + [rec('b2', 'B', 2, 2702, 2800, 2830, w_keep=5, must_move=0, L3_w_move='1', L4_w_waves='1')]
    _, st = run(R, ROWS, hold=[('a', 1, 2820, 0), ('n', 1, 2905, 0), ('b2', 0, 2702, 1)])
    lv = {l['level']: l for l in st['levels']}
    assert st['objective'] == 300 and lv[3]['objective'] == 0, st


def test_a_record_that_stays_is_held_there():
    # c may move (weight 100) but stays in the plan: the held first goal is
    # a 100 + n 100 = 200, not the 300 a free c would give.
    R = two() + [rec('c', 'C', 2, 2850, 2851, 2860, must_move=0, L4_w_waves='1')]
    _, st = run(R, ROWS, hold=[('a', 1, 2820, 0), ('n', 1, 2905, 0), ('c', 0, 2850, 0)])
    assert st['objective'] == 200, st


def test_the_first_goal_is_held():
    # c moves in the plan (300) and then waits for n (2 waves: c only fits
    # 2811-2815, within 10 of n's 2810). Staying would give 1 wave but cost
    # the first goal, so the answer is 2 waves and c still moves.
    R = two() + [rec('c', 'C', 2, 2850, 2811, 2815, must_move=0, L4_w_waves='1')]
    out, st = run(R, ROWS + [('c', 'n', 10)], hold=[('a', 1, 2820, 0), ('n', 1, 2905, 0), ('c', 1, 2812, 0)])
    lv = {l['level']: l for l in st['levels']}
    assert lv[4]['objective'] == -2 and out['c']['moved'] == '1', (out, st)


def test_a_release_of_a_fixed_choice_stops():
    err, _ = run(two(), ROWS, hold=[('a', 0, 2700, 1), ('n', 1, 2905, 0)], fail=True)
    assert "isn't optional" in err, err


def test_released_radar_that_must_move():
    # x must move and is optional: its release meets that. The plan is valid.
    R = [rec('x', 'X', 2, 2805, 2820, 2822, w_keep=5, L3_w_waves='1'), rec('y', 'Y', 2, 2700, 2821, 2821, L3_w_waves='1')]
    out, st = run(R, [('x', 'y', 10)], hold=[('x', 0, 2805, 1), ('y', 1, 2821, 0)])
    assert out['x']['released'] == '1' and st['levels'][-1]['objective'] == -1, (out, st)


def test_margin_rule_across_agencies_is_held():
    # a goes 2890 to 2805, where b (another agency) is today; b goes to
    # 2820. The 1 MHz pair is met only when b switches first: one rule
    # across agencies, 2 waves. With the pair's level before the rule's, the
    # held values are 1 and -1 and the pair stays met (b first).
    R = [rec('a', 'A', 2, 2890, 2805, 2805, xg_group='F', L4_w_cross='1', L5_w_waves='1'),
         rec('b', 'B', 2, 2805, 2820, 2820, xg_group='G', L4_w_cross='1', L5_w_waves='1')]
    out, st = run(R, [], soft=[('a', 'b', 1, 1, 3)], hold=[('a', 1, 2805, 0), ('b', 1, 2820, 0)])
    lv = {l['level']: l['objective'] for l in st['levels']}
    assert lv == {3: 1, 4: -1, 5: -2}, st
    assert int(float(out['b']['switch_seq'])) < int(float(out['a']['switch_seq'])), out


def test_the_last_goal_never_gets_worse():
    # However short the time, the last goal is at least the plan's own value
    # or the level has no plan (and the given plan is returned).
    out, st = run(two(), ROWS, hold=[('a', 1, 2806, 0), ('n', 1, 2905, 0)])
    assert st['levels'][-1]['objective'] >= st['held_last'], st


def test_steps_clear_ignores_a_released_record():
    # c (step 2, optional) is released, so it doesn't bind n at 2905.
    R = [rec('n', 'N', 1, 2810, 2905, 2905, L3_w_waves='1'), rec('c', 'C', 2, 2905, 2850, 2850, w_keep=5, L3_w_waves='1')]
    out, st = run(R, [('n', 'c', 10)], extra=['--steps-clear'], hold=[('n', 1, 2905, 0), ('c', 0, 2905, 1)])
    assert out['c']['released'] == '1' and f(out, 'n') == 2905, out


def test_steps_clear_margin_pair_never_makes_the_lower_step_wait():
    # n (step 1) has only 2905, where c (step 2) is today: the 1 MHz pair
    # would need c to switch first, which the option forbids: 0 met.
    R = [rec('n', 'N', 1, 2810, 2905, 2905, L4_w_waves='1'), rec('c', 'C', 2, 2905, 2850, 2850, L4_w_waves='1')]
    _, st = run(R, [], soft=[('n', 'c', 1, 1, 3)], extra=['--steps-clear'])
    assert st['levels'][0]['objective'] == 0, st


def test_steps_clear():
    # n (step 1) may take 2900-2910; c (step 2) sits at 2905 today and moves
    # to 2850. Row 10 MHz. Without the option n may wait for c (no loss); a
    # goal that wants n at 2905 (short of 2905) gets it. With it, n must
    # clear 2905 by 10, and no channel in 2900-2910 does: no plan.
    R = [rec('n', 'N', 1, 2810, 2900, 2910, L3_w_waves='1'), rec('c', 'C', 2, 2905, 2850, 2850, L3_w_waves='1')]
    out, st = run(R, [('n', 'c', 10)])
    assert st['levels'][0]['objective'] == -2, st
    err, _ = run(R, [('n', 'c', 10)], extra=['--steps-clear'], fail=True)
    assert 'no plan' in err, err


def test_steps_clear_leaves_the_other_direction():
    # c (step 2) may still wait for n (step 1): c takes 2805-2806, within 10
    # of n's 2810 today, so 2 waves and a plan exists.
    R = [rec('n', 'N', 1, 2810, 2900, 2910, L3_w_waves='1'), rec('c', 'C', 2, 2700, 2805, 2806, L3_w_waves='1')]
    out, st = run(R, [('n', 'c', 10)], extra=['--steps-clear'])
    assert st['levels'][0]['objective'] == -2, st
    assert int(float(out['n']['switch_seq'])) < int(float(out['c']['switch_seq'])), out


def test_steps_clear_margin_pair():
    # The same as test_steps_clear with a soft pair of 1 MHz: n at 2905 while
    # c is still there isn't met; n takes another channel and it is met.
    R = [rec('n', 'N', 1, 2810, 2905, 2906, L4_w_waves='1'), rec('c', 'C', 2, 2905, 2850, 2850, L4_w_waves='1')]
    out, st = run(R, [], soft=[('n', 'c', 1, 1, 3)], extra=['--steps-clear'])
    assert st['levels'][0]['objective'] == 1 and f(out, 'n') == 2906, (out, st)


def test_flags_need_mode_ordered():
    err, _ = run([rec('n', 'N', 1, 2810, 2900, 2910)], [], mode='any', extra=['--steps-clear'], fail=True)
    assert 'ordered' in err, err


if __name__ == '__main__':
    fails = 0
    for k, v in list(globals().items()):
        if k.startswith('test_'):
            try:
                v(); print('PASS', k)
            except Exception as e:
                fails += 1; print('FAIL', k, str(e)[:300])
    sys.exit(1 if fails else 0)
