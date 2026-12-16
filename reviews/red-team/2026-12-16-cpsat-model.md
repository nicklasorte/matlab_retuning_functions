# Red team review: CP-SAT assignment and plan checker

- **Date:** 2026-12-16
- **Target:** this repo at 9442359: `python/cpsat_assign_rev1.py`,
  `src/optimize/cpsat_assign_rev1.m` (optional records, phased mode), and
  `src/optimize/check_plan_switch_order_rev1.m`.
- **Reviewer:** independent agent; RT-01 rechecked against the code by the
  lead.
- **Verdict:** ship with fixes. No returned plan broke a rule, and every
  OPTIMAL objective matched brute force; one bug can stop a solve that has a
  plan.
- **Prior review:** none

## Summary

In modes `sequenced` and `phased`, a problem with optional records can repeat
the same plan until `max_rounds` and exit `CYCLE_LEFT` though a plan exists,
because the cycle cut adds literals that the current plan already satisfies.
The second goal also scores released records. The switch-order checker
matches its documented rule.

## Findings

### RT-01: A cycle cut can fail to remove the current plan, so the solve ends CYCLE_LEFT (major) — CONFIRMED

- **Location:** `python/cpsat_assign_rev1.py:304`.
- **Evidence:** the cut takes every record pair between the cycle's groups,
  released records included, and adds `act[k].Not()` for them, which is
  already true. `order_from` (line 240) builds edges only between moved
  records (`smv`); the cut doesn't apply the same test.
- **Failure scenario:** records `A,g1,1,10,20,20,10,0`;
  `Ap,g1,1,12,30,30,0,1`; `B,g2,1,20,10,10,10,0` (columns record_id, group,
  step, current, cand_lo, cand_hi, w_move, w_keep); rows `A,B,5` and
  `Ap,B,5`. Both modes return `CYCLE_LEFT` after 100 cuts; brute force finds
  objective 1. 9 of 750 random sequenced or phased instances failed this way,
  all with optional records.
- **Suggested fix:** add `and smv[p_] and smv[q_]` to the line 304 test. With
  it, the minimal case and all 9 failures return OPTIMAL, and 300 more
  brute-force instances pass.
- **Failing test:** none yet (the minimal case above is the test).

### RT-02: The second goal scores released records (major, latent) — CONFIRMED

- **Location:** lines 211–212, 219, 224–225, 233: `w2_stay`, `w2_freq`,
  `flag_below` and `w2_above` use the group's `mv` without `on(i)`.
- **Failure scenario:** mode any; B (cur 50, cand 0–10, w_move 1000); A
  (group a, cur 5, cand 0–10, w_keep 1, w2_freq 1); A2 (group a, cur 100,
  cand 200–210, w_move 0, w2_stay 5); row A–B 20. Output: A released, A2
  moved to 200, objective2 10; expected A2 stays (true objective2 5).
- **Suggested fix:** gate every second-goal term on `on(i)`, as the first-goal
  penalty does (line 192). No caller sets `w2_*` with optional records today.

### RT-03: `status` can say OPTIMAL when the first goal isn't proven (major with a second goal) — CONFIRMED

- **Location:** lines 326–333, 348; status comes from the second solve.
- **Evidence:** 70 dense records, 1 s limit, one `w2_stay` record: status
  OPTIMAL, objective 235, bound 364.
- **Suggested fix:** report both statuses, or the weaker one.

### RT-04: A fixed record and a mover in one group get no separation (major) — CONFIRMED

- **Location:** line 108 (domain filter skips same-group records) and line 142
  (pair constraints need two movers).
- **Failure scenario:** F (group g, step 0, at 5), M (group g, step 1, cand
  0–10), row 20: M moves to 0, 5 MHz from F.
- **Suggested fix:** reject such input, or bind M against F's frequency.

### RT-05: Mixed steps in one group break phased order (minor) — CONFIRMED

- **Location:** line 246 (group step = smallest step).
- **Suggested fix:** error when a group has more than one step.

### RT-06: A NaN or negative required separation is dropped silently (major) — CONFIRMED in Python

- **Location:** `cpsat_assign_rev1.py:91` (`r > 0` is false for NaN); the
  wrapper (`cpsat_assign_rev1.m:92`) doesn't check `required_mhz`.
- **Suggested fix:** error on non-finite or negative `required_mhz` in both.

### RT-07: Bad candidate ranges and steps are truncated (minor) — CONFIRMED

- `int(float())` at lines 79 and 102: range 0.5–0.7 moves a record to 0; step
  1.5 becomes 1; `cand_lo > cand_hi` silently means it can't move. NaN
  current frequency and Inf required separation fail with a raw traceback.

### RT-08: `must_move` is met by releasing an optional record (minor) — CONFIRMED

- Lines 195–198. Fits "released counts as cleared", but the help says a plan
  without the move is infeasible. Clarify the help or the rule.

### RT-09: `readtable` may change numeric-looking `record_id` values (minor) — PLAUSIBLE

- `cpsat_assign_rev1.m:139–142`. Use `detectImportOptions` with `record_id`
  as string. Not run (no MATLAB in the review workspace).

## Checks run

| Check | Result |
|---|---|
| Random instances, ≤4 records, brute force (any, sequenced, phased) | all valid; every OPTIMAL matches brute force; 2 + 2 CYCLE_LEFT with a plan (RT-01) |
| 70 percent optional records, shared groups | 100/100 per mode |
| ≤8 records, validity only | 0 invalid plans; 5 CYCLE_LEFT, all fixed by the RT-01 change |
| Switch-order checker against an independent replay and the any-order checker, 20,000 instances | 0 mismatches |
| Mutation analysis, 16 mutants | repo tests miss 6 (drop `on(y)` at line 151; any-mode optional binding; bonus to released; drop `act` in cuts; step tie-break; penalty ignores release) |

## Not run

- The MATLAB tests and wrapper, and `check_plan_switch_order_rev1.m` itself
  (Python ports were tested). RT-09 untested.
- Random brute force of the second goal.

## Refuted

7 candidate findings dropped.
