# Red team review: stage 2g link budget cases

- **Date:** 2026-12-16
- **Target:** this repo at 9442359 (stage 2g: `retune_step2_cases_rev1`,
  `read_link_budget_cases_rev1`, `combine_screens_rev1`,
  `write_case_config_rev1`, `retune_step2_pathloss_rev1` with
  `screen_cases`, `retune_pipeline_rev1` wiring), with the link budget
  library at a81995c (`pathloss_cache_rev1` reliability arrays,
  `mag_type_curves_rev1`, `mag_curve_percentile_rev1`).
- **Reviewer:** independent agent; findings RT-01 and RT-02 rechecked
  against the code by the lead.
- **Verdict:** ship with fixes
- **Prior review:** none

## Summary

A case whose ITM reliability gives less path loss than the run setting's
reliability can silently miss pairs that a separate run at that
reliability would add, because screen-miss promotion uses only the base
reliability's column. No error is raised. The existing equality check
(an I/N case at the base reliability) can't show this.

## Findings

### RT-01: Screen-miss promotion uses only the base reliability (critical) — PLAUSIBLE

- **Location:** `src/pipeline/retune_step2_pathloss_rev1.m:173` sets
  `pathloss_db` from `k_base`; line 202 calls `promote_screen_misses_rev1`
  on it (`pathloss_db < rpl_db`). `retune_step2_cases_rev1.m:105` swaps
  in the case's column after promotion is fixed.
- **Evidence:** traced; a Python model of the decision logic missed
  4,749 of 20,000 random near-threshold pairs.
- **Failure scenario:** a checked dropped pair with required loss
  150 dB, terrain loss 150.5 dB at the base reliability and 149.0 dB at
  the case reliability. A separate run promotes it; stage 2g gives it
  0 MHz with basis `dropped_check_terrain`.
- **Suggested fix:** rerun `promote_screen_misses_rev1` in the case loop
  on the case's column, or promote when any reliability column is below
  `rpl_db`.
- **Failing test:** none yet.

### RT-02: A non-numeric `in_db` runs as blank (major) — CONFIRMED by reading

- **Location:** `read_link_budget_cases_rev1.m:39` (`str2double` gives
  NaN) and `:46` (`NaN < floor` is false); `write_case_config_rev1.m:35`.
- **Failure scenario:** "6 dB", a Unicode minus "−6", or "Inf" runs with
  the pair inputs, and the summary shows NaN or Inf as if requested.
- **Suggested fix:** allow NaN only for an empty cell; reject non-finite
  values.

### RT-03: Less strict cases carry the union's screen columns (major) — CONFIRMED by trace

- **Location:** `combine_screens_rev1.m:31,33` (max `rpl_db`,
  `se_limit_km`), carried to the output through
  `required_separation_rev1` and the `_in_parameters` CSV.
- **Failure scenario:** a case with a smaller screen reports the
  strictest case's `rpl_db` and `se_limit_km`; in `_evaluated`, pairs
  outside its own screen get `on_tune_ok` or `icm` instead of
  `outside_screen`. Required separations can still match; row-for-row
  equality with a separate run holds only for the largest screen.
- **Suggested fix:** keep per-case screen columns, or state the claim as
  "required separations match".

### RT-04: Case ids that differ only in letter case collide (major) — CONFIRMED

- **Location:** `read_link_budget_cases_rev1.m:31,34`.
- **Failure scenario:** "Base" and "base" share a folder on macOS and
  Windows; the second overwrites the first.
- **Suggested fix:** require ids unique after `lower`; reject reserved
  Windows names.

### RT-05: `%.10g` names can round and collide (minor) — CONFIRMED

- **Location:** `retune_step2_pathloss_rev1.m:176`,
  `retune_step2_cases_rev1.m:100`, `write_case_config_rev1.m:34,44`.
- **Failure scenario:** 20 and 20.00000000001 both map to
  `pathloss_db_r20`; 99.999999999 is written as 100.
- **Suggested fix:** check column names are unique and round-trip.

### RT-06: The screen-hash check can't fail in stage 2g (minor) — CONFIRMED by trace

- **Location:** `retune_step2_cases_rev1.m:108` stamps the table with the
  same `cfg_k` that the later check compares against.
- **Suggested fix:** check the table's base hash before overwriting it.

### RT-07: Two-level I/N ignores a case's `in_db` in the link budget (minor) — CONFIRMED by trace

- **Location:** `write_case_config_rev1.m:35-37`; the two-level branch of
  `required_separation_rev1`.
- **Suggested fix:** error when two-level mode meets a finite case
  `in_db`. The mode is off today.

### RT-08: The MAG curve functions aren't wired in; point-mass edge case (minor)

- Nothing in the pipeline calls `mag_type_curves_rev1` or
  `mag_curve_percentile_rev1`; each case recomputes gain. A distribution
  with all probability in one bin gives an empty curve, so
  `mag_curve_percentile_rev1` errors where `mag_pair_cdf_rev1` returns
  that bin's gain.

### RT-09: Rerun housekeeping (minor)

- The stage record covers only `cases_summary.csv`; folders for removed
  cases stay; stage 2g reads terrain again after stage 2a.

### RT-10: No test runs `retune_step2_cases_rev1` or the `screen_cases` branch (major test gap)

- Mutations not caught: wrong reliability column in the case loop,
  `k_base` replaced by 1, NaN `in_db` used in the screen loop.

## Checks run

| Check | Result |
|---|---|
| Curve percentile rule against the library rule, 19,791 random curves with ties | 0 mismatches |
| Union screen covers each case's screen, 5,000 random trials | 0 violations |
| Promotion: separate run against union, 20,000 trials | 4,749 missed (RT-01) |
| Case-id regex | "Base" and "base" both accepted |
| `%.10g` naming | collision and rounding shown |
| Mutation analysis, 9 mutants | 5 caught, 4 missed |

## Not run

- MATLAB wasn't available to the reviewer: no `runtests`, `checkcode`,
  or end-to-end stage 2g run. A failing MATLAB test for RT-01 and RT-02
  would confirm them.

## Refuted

7 candidate findings dropped.
