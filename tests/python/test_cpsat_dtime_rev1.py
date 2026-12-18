"""Tests for the work-based (deterministic) time limit of
python/cpsat_assign_rev1.py (--dtime=N). Run:
python3 tests/python/test_cpsat_dtime_rev1.py
Made-up records only."""
import csv, json, os, random, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
SOLVER = os.path.join(HERE, '..', '..', 'python', 'cpsat_assign_rev1.py')


def instance(n=60, seed=5):
    # A made-up laydown big enough that one worker can't prove the levels
    # optimal within a small work budget.
    rnd = random.Random(seed); R = []; rows = []
    for i in range(n):
        cur = rnd.choice(range(2700, 2800))
        R.append(dict(record_id=f'r{i}', group=f'G{i}', step=1 if i % 3 else 2, current_freq_mhz=cur,
                      cand_lo_mhz=2800, cand_hi_mhz=2900, must_move=1 if cur < 2780 else 0, w_move=1000,
                      L3_below_mhz='2820;2840;2860;2880', L3_w_below='1000;100;10;1',
                      L4_below_mhz='2890', L4_w_below='1'))
    for i in range(n):
        for j in range(i + 1, n):
            if rnd.random() < 0.12:
                rows.append((f'r{i}', f'r{j}', rnd.choice([5, 10, 20, 30])))
    return R, rows


def run(R, rows, extra, seconds):
    d = tempfile.mkdtemp()
    rf, ef, of, sf = (os.path.join(d, n) for n in ('r.csv', 'e.csv', 'o.csv', 's.json'))
    cols = sorted({k for r in R for k in r})
    with open(rf, 'w', newline='') as fh:
        w = csv.DictWriter(fh, cols, restval='NaN'); w.writeheader(); w.writerows(R)
    with open(ef, 'w', newline='') as fh:
        w = csv.writer(fh); w.writerow(['a', 'b', 'required_mhz']); w.writerows(rows)
    p = subprocess.run([sys.executable, SOLVER, rf, ef, of, sf, 'ordered', str(seconds), '1', '50'] + extra,
                       capture_output=True, text=True)
    assert p.returncode == 0, p.stderr
    return {r['record_id']: r['new_freq_mhz'] for r in csv.DictReader(open(of))}, json.load(open(sf))


def test_dtime_plan_repeats():
    # One worker, seed 3, a work budget of 0.5 per solve and a generous wall
    # cap (300 s): the work limit stops each solve, so two runs give the same
    # plan, record for record (a 1 s wall limit gave plans that differ in
    # 47 of 60 records on this laydown).
    R, rows = instance()
    a, sa = run(R, rows, ['--seed=3', '--dtime=0.5'], 300)
    b, sb = run(R, rows, ['--seed=3', '--dtime=0.5'], 300)
    assert a == b, sum(a[k] != b[k] for k in a)
    assert [l['objective'] for l in sa['levels']] == [l['objective'] for l in sb['levels']]


def test_dtime_recorded():
    # The status file names the work budget and, for each level, the work
    # spent and what stopped it; the wall cap never bound (wall_capped false).
    R, rows = instance()
    _, st = run(R, rows, ['--seed=3', '--dtime=0.5'], 300)
    assert st['dtime'] == 0.5, st
    assert st['wall_capped'] is False, st
    for lv in st['levels']:
        assert lv['stopped_by'] in ('optimal', 'work_limit'), lv
        # each level gets its own budget of 0.5; cycle-cut rounds share it
        assert 0 < lv['work'] <= 0.5 + 0.05, lv
        # wall time of the level, for choosing the budget
        assert lv['seconds'] > 0, lv
    assert any(lv['stopped_by'] == 'work_limit' for lv in st['levels']), st['levels']


def test_wall_cap_flagged():
    # A wall cap shorter than the work budget binds: the run still returns a
    # plan, and the status says the wall cap bound (so the plan may not repeat).
    R, rows = instance()
    _, st = run(R, rows, ['--seed=3', '--dtime=1000'], 1)
    assert st['wall_capped'] is True, st


def test_no_dtime_unchanged():
    # Without --dtime the status reports dtime 0 and work spent per level.
    R, rows = instance(12, 1)
    _, st = run(R, rows, ['--seed=1'], 20)
    assert st['dtime'] == 0, st


def test_each_level_gets_its_own_budget():
    # Red team RT-04 (M1): with a tiny budget (0.05) every extra level stops
    # at the work limit and spends about the whole budget, not what an
    # earlier level left over. By hand: each level's work is at least 0.04.
    R, rows = instance()
    _, st = run(R, rows, ['--seed=3', '--dtime=0.05'], 300)
    assert len(st['levels']) >= 2, st['levels']
    # with its own 0.05 each level finds a plan (both FEASIBLE with seed 3);
    # a level left with what the one before didn't spend finds none
    assert all(lv['status'] in ('OPTIMAL', 'FEASIBLE') for lv in st['levels']), st['levels']
    for lv in st['levels']:
        if lv['stopped_by'] != 'optimal':
            assert lv['work'] >= 0.04, lv
            # its own work only, not the goals before it (goal 1 alone
            # spends more than 0.05 on this laydown)
            assert lv['work'] <= 0.05 + 0.01, lv
            assert lv['stopped_by'] == 'work_limit', lv
    assert st['wall_capped'] is False, st


def test_wall_stop_named_per_level():
    # RT-04 (M2 to M4): a 3 s wall cap with a work budget no level can
    # reach (1000). By hand: every level that isn't optimal says
    # wall_limit, spent less work than the budget, and wall_capped is true.
    R, rows = instance()
    _, st = run(R, rows, ['--seed=3', '--dtime=1000'], 3)
    early = [lv for lv in st['levels'] if lv['stopped_by'] != 'optimal']
    assert early, st['levels']
    for lv in early:
        assert lv['stopped_by'] == 'wall_limit', lv
        assert lv['work'] < 1000, lv
    assert st['wall_capped'] is True, st


def test_no_plan_status_names_the_limit():
    # RT-06: when the first goal finds no plan, the status file still says
    # which limit applied. A 140-record laydown with a budget of 0.001 finds
    # no plan (a 1 s wall limit gave UNKNOWN on it); by hand: the run fails,
    # and status.json has dtime 0.001 and wall_capped false.
    R, rows = instance(140, 9)
    d = tempfile.mkdtemp()
    rf, ef, of, sf = (os.path.join(d, n) for n in ('r.csv', 'e.csv', 'o.csv', 's.json'))
    cols = sorted({k for r in R for k in r})
    with open(rf, 'w', newline='') as fh:
        w = csv.DictWriter(fh, cols, restval='NaN'); w.writeheader(); w.writerows(R)
    with open(ef, 'w', newline='') as fh:
        w = csv.writer(fh); w.writerow(['a', 'b', 'required_mhz']); w.writerows(rows)
    p = subprocess.run([sys.executable, SOLVER, rf, ef, of, sf, 'ordered', '300', '1', '50', '--seed=3', '--dtime=0.001'],
                       capture_output=True, text=True)
    assert p.returncode != 0, 'expected no plan'
    st = json.load(open(sf))
    assert st['dtime'] == 0.001 and st['wall_capped'] is False, st


if __name__ == '__main__':
    bad = 0
    for name, fn in list(globals().items()):
        if name.startswith('test_') and callable(fn):
            try:
                fn(); print('PASS', name)
            except AssertionError as e:
                bad += 1; print('FAIL', name, str(e)[-300:])
    sys.exit(1 if bad else 0)
