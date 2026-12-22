"""Tests for the "switch first" goal level (L<k>_first_groups, L<k>_w_first)
of python/cpsat_assign_rev1.py. Run: python3 tests/python/test_cpsat_first_rev1.py
Made-up records only. Expected values are worked out by hand in comments.

The level earns a group's weight when every record of the group is cleared
(moved, or released) and no switch rule makes its radar wait for another
radar (it can switch in wave 1)."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from test_cpsat_levels_rev1 import freq, rec, run  # noqa: E402


# n moves 2850 -> 2990 (fixed end); a must move from 2750 into its range;
# row a-n 10 MHz. a's new frequency within 10 MHz of n's current 2850
# (2841..2859) makes the rule n -> a (a waits for n).
def pair(a_lo, a_hi, **kw):
    return [rec('n', 'N', 1, 2850, 2990, 2990, must_move=1),
            rec('a', 'A', 1, 2750, a_lo, a_hi, must_move=1, **kw)]


def test_first_level_avoids_the_rule():
    # a in 2840-2870 can clear n's current (2840, or 2860 and up): no rule,
    # group U1 (weight 5) earns 5.
    out, st = run(pair(2840, 2870, L3_first_groups='U1', L3_w_first='5'), [('a', 'n', 10)])
    assert st['levels'][0]['objective'] == 5, st
    assert abs(freq(out, 'a') - 2850) >= 10, out


def test_first_level_forced_rule_earns_nothing():
    # a in 2845-2855 can't clear n's current: a waits, U1 earns 0.
    out, st = run(pair(2845, 2855, L3_first_groups='U1', L3_w_first='5'), [('a', 'n', 10)])
    assert st['levels'][0]['objective'] == 0, st


def test_group_needs_every_radar():
    # b is forced to wait (2845-2855); a can be first. One group with both:
    # 0. Separate groups U1 (a, 5) and U2 (b, 7): 5.
    base = [rec('n', 'N', 1, 2850, 2990, 2990, must_move=1)]
    rows = [('a', 'n', 10), ('b', 'n', 10)]
    R = base + [rec('a', 'A', 1, 2750, 2840, 2870, must_move=1, L3_first_groups='U1', L3_w_first='5'),
                rec('b', 'B', 1, 2760, 2845, 2855, must_move=1, L3_first_groups='U1', L3_w_first='5')]
    out, st = run(R, rows)
    assert st['levels'][0]['objective'] == 0, st
    R = base + [rec('a', 'A', 1, 2750, 2840, 2870, must_move=1, L3_first_groups='U1', L3_w_first='5'),
                rec('b', 'B', 1, 2760, 2845, 2855, must_move=1, L3_first_groups='U2', L3_w_first='7')]
    out, st = run(R, rows)
    assert st['levels'][0]['objective'] == 5, st


def test_record_in_two_groups():
    # a belongs to U1 (5) and U2 (7) and can be first: 12.
    out, st = run(pair(2840, 2870, L3_first_groups='U1;U2', L3_w_first='5;7'), [('a', 'n', 10)])
    assert st['levels'][0]['objective'] == 12, st


def test_group_needs_its_records_cleared():
    # c may stay (no must_move, w_move 0) or move to 2800 with no rule.
    # The level makes it move: 3. A record that can't move (its only
    # channel, 2800, is within 10 MHz of fixed record x at 2805) earns 0.
    R = [rec('c', 'C', 1, 2750, 2800, 2800, L3_first_groups='U1', L3_w_first='3')]
    out, st = run(R, [])
    assert st['levels'][0]['objective'] == 3 and out['c']['moved'] == '1', (out, st)
    R = [rec('c', 'C', 1, 2750, 2800, 2800, L3_first_groups='U1', L3_w_first='3'),
         rec('x', 'X', 0, 2805, 2805, 2805)]
    out, st = run(R, [('c', 'x', 10)])
    assert st['levels'][0]['objective'] == 0 and out['c']['moved'] == '0', (out, st)


def test_first_level_never_costs_goal1():
    # a is a core record (w_move 1000) whose only channel waits for n: it
    # still moves; the level earns 0.
    out, st = run(pair(2850, 2850, w_move=1000, L3_first_groups='U1', L3_w_first='100000'), [('a', 'n', 10)])
    assert out['a']['moved'] == '1' and st['levels'][0]['objective'] == 0, (out, st)


def test_two_records_one_radar_count_once():
    # Radar A has two records, both able to be first: group U1 earns 5 once.
    R = [rec('n', 'N', 1, 2850, 2990, 2990, must_move=1),
         rec('a1', 'A', 1, 2750, 2840, 2870, must_move=1, L3_first_groups='U1', L3_w_first='5'),
         rec('a2', 'A', 1, 2760, 2880, 2900, must_move=1, L3_first_groups='U1', L3_w_first='5')]
    out, st = run(R, [('a1', 'n', 10), ('a2', 'n', 10), ('a1', 'a2', 5)])
    assert st['levels'][0]['objective'] == 5, st


def test_mismatched_lists_stop():
    err, _ = run(pair(2840, 2870, L3_first_groups='U1;U2', L3_w_first='5'), [('a', 'n', 10)], fail=True)
    assert 'L3_first_groups' in err, err


def test_group_weight_must_agree():
    # One group with two weights on two records is a data error.
    R = [rec('a', 'A', 1, 2750, 2840, 2870, must_move=1, L3_first_groups='U1', L3_w_first='5'),
         rec('b', 'B', 1, 2760, 2880, 2900, must_move=1, L3_first_groups='U1', L3_w_first='6')]
    err, _ = run(R, [], fail=True)
    assert 'U1' in err, err


def test_first_level_needs_ordered_mode():
    err, _ = run(pair(2840, 2870, L3_first_groups='U1', L3_w_first='5'), [('a', 'n', 10)], mode='any', fail=True)
    assert 'ordered' in err, err



def test_level_reported_when_no_group_can_earn():
    # Red team 2026-12-22 RT-06: f is fixed (step 0), so U1 can't clear and
    # earns 0. The level still runs and reports objective 0 (by hand: 0).
    R = [rec('a', 'A', 1, 2750, 2800, 2800, L3_first_groups='U1', L3_w_first='5'),
         rec('f', 'F', 0, 2760, 2760, 2760, L3_first_groups='U1', L3_w_first='5')]
    out, st = run(R, [])
    lv = {e['level']: e['objective'] for e in st['levels']}
    assert lv.get(3) == 0, st


def test_met_margin_pair_blocks_even_with_no_weight():
    # Red team 2026-12-22 RT-07: soft margin row a-n 10 MHz with weight 0 at
    # level 3 (so the solver gains nothing by marking it honored). a must sit
    # in 2845-2855, within 10 MHz of n's current 2850, and the pair is met new
    # to new (n at 2990), so the plan's waves make the rule n -> a. U1 must
    # earn 0 at level 4 (by hand: 0), whatever the margin literal says.
    R = [rec('n', 'N', 1, 2850, 2990, 2990, must_move=1),
         rec('a', 'A', 1, 2750, 2845, 2855, must_move=1, L4_first_groups='U1', L4_w_first='5')]
    out, st = run(R, [], soft=[('a', 'n', 10, 0, 3)])
    lv = {e['level']: e['objective'] for e in st['levels']}
    assert lv.get(4) == 0, st


def test_margin_rule_blocks_first():
    # Red team 2026-12-22 (mutation check): the same pair with weight 1. The
    # margin level earns 1 (met) and U1 earns 0 (by hand: 1 and 0).
    R = [rec('n', 'N', 1, 2850, 2990, 2990, must_move=1),
         rec('a', 'A', 1, 2750, 2845, 2855, must_move=1, L4_first_groups='U1', L4_w_first='5')]
    out, st = run(R, [], soft=[('a', 'n', 10, 1, 3)])
    lv = {e['level']: e['objective'] for e in st['levels']}
    assert lv[3] == 1 and lv[4] == 0, st


def test_non_mover_in_group_does_not_crash():
    # Red team 2026-12-22 (mutation check): a record with step 0 in a group
    # stops nothing; the group earns 0 (by hand: 0).
    R = [rec('a', 'A', 1, 2750, 2840, 2870, must_move=1, L3_first_groups='U1', L3_w_first='5'),
         rec('x', 'X', 0, 2950, 2950, 2950, L3_first_groups='U1', L3_w_first='5')]
    out, st = run(R, [])
    assert {e['level']: e['objective'] for e in st['levels']}.get(3) == 0, st

if __name__ == '__main__':
    fails = 0
    for k, v in list(globals().items()):
        if k.startswith('test_'):
            try:
                v(); print('PASS', k)
            except Exception as e:
                fails += 1; print('FAIL', k, str(e)[:300])
    sys.exit(1 if fails else 0)
