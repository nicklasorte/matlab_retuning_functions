# Red team review: pipeline code (stage hashes, stage workbooks, step 3 keep and reinsert)

DRAFT//PRE-DECISIONAL

- **Date:** 2026-12-15
- **Target:** `matlab_retuning_functions@45554f5`, every commit since
  2026-12-14 (96 commits, first `eb2265c`); newest work first: the pipeline
  stages and stage hashes, stage workbooks, the path loss lookup, and the
  step 3 keep and reinsert passes
- **Reviewer:** independent agent (didn't write the code). Same model
  family as the drafter; a human should also review before the pipeline's
  results leave the study.
- **Verdict:** ship with fixes
- **Prior review:** the December 15 step 3 review (RT-01 to RT-06), kept
  outside this repo

## Summary

The stage workbook works as claimed: a run in a fresh folder with only the
two Excel inputs and the path loss workbook (empty cache, empty terrain
folder) reproduced every step 1 and step 2 CSV byte for byte, and every
step 3 CSV once the clock-based run ID is set aside. The most serious
problem is that the stage hashes cover only each stage's own wrapper file:
a change to the step 3 solver code (`src/optimize`) leaves step 3 marked
"inputs unchanged, skipped", so a fixed solver can silently keep an old
plan. The pipeline orchestration and the path loss lookup have no tests;
4 of 13 mutants there survive.

## Prior findings

| ID | Finding | Status | Evidence |
|---|---|---|---|
| RT-01 | Kept GA-conflict radars could move in the final plan | Fixed | `reinsert_kept_rev1` runs after the plan solves (`retune_step3_staged_rev1.m:213-220`). Mutants that pin other movers to their current channel (m09) or move only one record of a group (m13) are caught by `test_reinsert_kept_rev1` and the step 3 test. |
| RT-02 | Tests miss radar-group and boundary mutations | Open (partly fixed) | The equal-separation mutant (`<` to `<=`, m08) is now caught, and the step 3 test reads the plan CSV and the kept `step`. Keeping only the conflicting record instead of its whole radar in the GA-keep branch (m11) still passes all 122 tests. Draft failing test below. |
| RT-03 | Summary line missing when a step has no movers | Fixed | `margin_text` (`retune_step3_staged_rev1.m:275-282`); the step 3 test run printed "smallest margin none (no movers)" and asserts no `<missing>` line. |
| RT-04 | Optional separation summary hides unmet pairs | Fixed | Summary line now ends "not met in the plan N"; seen in the end-to-end run summary. |
| RT-05 | GA-conflict path doesn't drop optional separations first | Fixed in code, untested | Lines 157-165 drop optional separations among the conflicting radars and solve again. Disabling that branch (m10) passes every test: see RT-09. |
| RT-06 | Round cap error names the wrong cause | Fixed | Lines 202-205 name the 200-round cap. The cap is still a constant, not a setting (no change in risk). |

## Findings

### RT-07: Stage hashes ignore the code that each stage calls (major) — CONFIRMED

- **Location:** `src/pipeline/retune_pipeline_rev1.m:155` (`code()` adds one
  file per stage), `:166`, `:187`, `:200`, `:206`, `:216`, `:236-237`;
  `stage_inputs_hash` (`:311-318`) adds commits only when `isdeployed`.
- **Evidence:** The step 3 hash covers `retune_step3_staged_rev1.m` and
  `retune_step3_unblock_rev1.m` only. Every function they call from
  `src/optimize` (`solve_exact_rev1`, `ga_solve_rev1`,
  `ga_conflict_pairs_rev1`, `reinsert_kept_rev1`,
  `build_staged_problem_rev1`, `check_plan_delta_f_rev1`,
  `write_plan_csv_rev1`, and others) and the step 2 helpers in
  `src/pipeline` (`step2_split_groups_rev1`, `retune_states_tag_rev1`) are
  outside every hash, and when running from source the pipeline's own
  commit isn't hashed either. End-to-end check on the reviewer's scratch
  copy at `45554f5`: after a finished run, one line was added to
  `src/optimize/write_plan_csv_rev1.m` (an extra plan column). The rerun
  logged "Step 3_plans: inputs unchanged, skipped" and the plan CSVs had
  no new column; the recorded step 3 hash was identical before and after
  the edit. With the stage record moved aside, the same code wrote the
  column into every plan row of each round.
- **Failure scenario:** A solver fix (for example a later change to
  `reinsert_kept_rev1` or `solve_exact_rev1` alone) is pulled by moving
  `pipeline_ref`; the rerun on an existing rev folder skips step 3 and
  briefs the old plan as current. Claim C1 ("skipped only when inputs,
  settings, and code are unchanged") doesn't hold.
- **Suggested fix:** Add the pipeline commit (`env.code_commit`) to every
  stage hash when running from source, as the compiled app already does,
  or hash every file under `src/` for each stage. A dirty checkout should
  hash the files, not the commit.
- **Failing test:** `test_rt_pipeline_hash_covers_code_rev1` (draft, not
  committed; a source guard, since the hash is a local function). Fails at
  `45554f5`: "step 3 stage hash ignores src/optimize".

### RT-08: Pipeline orchestration and the path loss lookup have no tests (major) — CONFIRMED

- **Location:** `retune_pipeline_rev1.m` (`stage`, `in_hash_files`,
  `save_workbook`), `retune_step2_pathloss_rev1.m` (`lookup_pathloss`,
  `:157-175`), `retune_app_run_rev1.m`, `retune_setup_rev1.m`, and the
  step wrappers `retune_step1_clean_gmf_rev1`, `retune_step2_gain_rev1`,
  `retune_step2_sync_gain_rev1`, `retune_step2_link_budget_rev1`,
  `retune_step3_unblock_rev1`: no file in `tests/` names them. The repo
  rule asks for a test per function and a synthetic end-to-end laydown.
- **Evidence:** Mutation run (table under "Checks run"). These mutants
  pass all 122 tests:
  - m02: `cache_dir` kept in the stage hash (breaks the claim that the
    cache folder doesn't matter).
  - m03: path separators and the work folder kept in hashed settings
    (breaks the cross-machine workbook match).
  - m07: transmitter and receiver takeoff angles swapped in the path loss
    lookup (every receiver run gets wrong gains; only an end-to-end
    compare would notice).
  - m12: `force` ignored when a stage is up to date.
- **Failure scenario:** A refactor of the lookup swaps or misaligns a
  column; the receiver run silently gives different link budgets than the
  run that computed path loss, and no test fails.
- **Suggested fix:** Add a synthetic pipeline test (made-up radars,
  synthetic terrain-free paths, free-space or a stub ITM) that runs once to
  write the stage workbook and once from it, and asserts identical CSVs;
  add unit tests for the hash normalization (cache folder, `\` and `/`,
  CR LF) and for `force`.
- **Failing test:** none written; the surviving mutants are the evidence.

### RT-09: The RT-05 fix isn't tested (minor) — CONFIRMED

- **Location:** `src/pipeline/retune_step3_staged_rev1.m:157-165`
- **Evidence:** Mutant m10 (`if any(in_conf)` to `if false`, matched once,
  in the GA-conflict branch) passes all 122 tests. No step 3 fixture has an
  optional separation between GA-conflicting radars.
- **Failure scenario:** A later edit removes the drop; GA conflicts on
  1 MHz optional edges again keep radars that could move.
- **Suggested fix:** Extend `test_step3_keeps_ga_conflicts_rev1` with an
  `_evaluated` file that makes one conflicting pair optional, and assert
  it lands in `optional_<run_id>.csv` with `dropped` true and the radar
  isn't kept.
- **Failing test:** none written.

### RT-10: A study result is written in a public code comment (minor) — CONFIRMED

- **Location:** `src/optimize/reinsert_kept_rev1.m:14-16`
- **Evidence:** The help text names a study rev and region and gives how
  many kept radars fit back in on that run. The repo rule says real-data
  results and pre-decisional material aren't kept here. (`git grep` and
  `git log -p` over `eb2265c^..HEAD` found no other study results, GMF
  data, serials, credentials, or private repo names.)
- **Failure scenario:** A pre-decisional count is public before it's
  cleared.
- **Suggested fix:** Replace the sentence with a generic statement ("a GA
  stopped by its limit can leave conflicts a better plan would clear"). It
  stays in history; decide whether that matters.
- **Failing test:** not applicable.

### RT-11: Off Nick's machines, the run file makes folders named after Windows drives (minor) — CONFIRMED

- **Location:** `run_retune_rev1.m:78-83`, `:92-103`
- **Evidence:** Any computer other than Nick's Mac takes the server block
  (`Z:\...` code folder, `P:\...` terrain folder). On macOS, in a temporary
  folder, `isfolder("P:\Matlab_Terrain")` was false and `mkdir` then made a
  folder literally named `P:\Matlab_Terrain` in the current folder;
  `fullfile` gives `Z:\Matlab_Repos/matlab_retuning_functions`. On Linux or
  another Mac the run downloads code and terrain into those relative
  folders without an error. The header documents the block (so C5's
  exception covers it), but the failure is silent, not loud.
- **Failure scenario:** A colleague on Linux runs the file unchanged;
  terrain (tens of GB) lands under the current folder in a folder named
  `P:\Matlab_Terrain`.
- **Suggested fix:** Use the server block only when `ispc`; otherwise
  error with "set code_folder and terrain_folder for this computer", or
  fall back to the documented defaults.
- **Failing test:** not applicable (script).

### RT-12: Step 3 outputs aren't byte-identical between runs (minor) — CONFIRMED

- **Location:** `src/pipeline/retune_step3_staged_rev1.m:221` (run ID from
  the clock), `:260` (solve time in the summary)
- **Evidence:** In the end-to-end compare, 16 step 3 files matched byte for
  byte, 6 matched only after replacing the run ID timestamp (file and
  folder names, the plan `run_id` column), and `run_summary.txt` differed
  in the solve time. The plan values are identical. Claim C2 holds for
  steps 1 and 2 and for step 3 values, not for step 3 bytes.
- **Failure scenario:** Someone diffs two runs' step 3 folders to prove
  reproducibility and sees every file differ.
- **Suggested fix:** State the exception in the README, or add a
  normalized compare script that ignores the run ID and timings.
- **Failing test:** not applicable.

## Checks run

| Check | Result |
|---|---|
| P1 `runtests("tests")`, fresh copy of `45554f5` (with `config/`), dependency repos at their pinned commits on the path, MATLAB R2025b | 122 of 122 pass (no pool tests in the suite) |
| P1 `checkcode` on the 61 `.m` files added or changed since `eb2265c^` | 0 messages |
| P2 mutation check, 13 mutants, each replacement matched exactly once in the intended function | 7 caught, 6 missed (RT-02, RT-08, RT-09) |
| P3 producer run: two-state test rev, empty cache, terrain from the existing drive, no pool | Path loss computed (none from cache); stage workbook saved; finished |
| P3 receiver run: fresh folder with only the GMF and inputs workbooks plus the stage workbook; empty cache and empty terrain folder; separate code checkout | Log: "using stage_2a_pathloss_rev<N>.xlsx (same inputs)", "no terrain run"; terrain folder still empty afterward; every stage hash equal to the producer's |
| P3 compare | Step 1 and 2: 29 of 29 CSVs byte-identical; differences only in logs (paths, timings) and the site map PNG. Step 3: values identical (RT-12) |
| P3 missing path | Workbook rebuilt with one path row removed and its hash updated: run stopped in `lookup_pathloss` with "lacks 1 of the ... ITM paths" (`retune:pathlossLookup`, line 171); no terrain downloaded |
| C1 code change | Step 3 skipped after a `src/optimize` edit (RT-07) |
| C3 restore | Code read plus tests: temporary files are hash-checked before any move; a mismatch deletes them and errors (mutant m04 caught) |
| C4 keep and reinsert | Code read: keep list is moving nodes only; optional separations dropped first; reinsert uses required edges and the any-order rule; group moves together (m13 caught); group keep in the GA branch untested (RT-02) |
| P4 hygiene, `eb2265c^..HEAD` diffs, messages, and `HEAD` | No "FAA ", private repo names, `Z:\` outside the documented run-file block, API keys, or data files added; one study count in a comment (RT-10) |
| P5 | Every new function has an `arguments` block except `retune_lower48_rev1` (no inputs) and the `run_retune_rev1` script; every `error()` has a `retune:` identifier; 17 new functions have no test that names them (RT-08) |

Mutation table (all 122 tests run for each):

| Mutant | Where | Result |
|---|---|---|
| m01 CR LF test compares to CR | `file_sha256_rev1` | Caught |
| m02 keep `cache_dir` in the hash | `retune_pipeline_rev1>in_hash_files` | Missed |
| m03 no path normalization in hashed settings | `retune_pipeline_rev1>in_hash_files` | Missed |
| m04 skip the restored-file hash check | `stage_workbook_restore_rev1` | Caught |
| m05 ignore the workbook's input hash | `stage_workbook_restore_rev1` | Caught |
| m06 treat a lookup workbook as an outputs workbook | `stage_workbook_restore_rev1` | Caught |
| m07 swap takeoff angles in the lookup | `retune_step2_pathloss_rev1>lookup_pathloss` | Missed |
| m08 conflict test `<` to `<=` | `ga_conflict_pairs_rev1` | Caught |
| m09 other movers on current, not planned, channel | `reinsert_kept_rev1` | Caught |
| m10 no optional-separation drop on GA conflicts | `retune_step3_staged_rev1` | Missed |
| m11 keep only the conflicting record, not its radar | `retune_step3_staged_rev1` | Missed |
| m12 ignore `force` | `retune_pipeline_rev1>stage` | Missed |
| m13 reinsert moves only one record of a group | `reinsert_kept_rev1` | Caught |

Draft failing tests (scratch only, not committed):

- `test_rt_step3_ga_keep_group_rev1`: two-record radars in the
  planted-infeasible step 3 laydown; passes at `45554f5`, fails under m11.
- `test_rt_pipeline_hash_covers_code_rev1`: fails at `45554f5` (RT-07).

## Not run

- Parallel pool paths (`use_pool = true`) in the pipeline runs: the
  review used no pool in the shared session or the detached runs. They
  would show whether the pool's path and terrain environment reach the
  lookup run; the lookup itself doesn't use the pool.
- Windows and Linux runs: no such machine. A Windows run would show
  whether CR LF checkouts and `\` paths give the same stage hashes; the
  unit test for CR LF passes and m03 shows the separator code is untested.
- A GA-conflict round on real inputs: the two-state run solved exactly, so
  the keep and reinsert branches ran only in the synthetic tests.
- Compiled app (`isdeployed`) hashing: not built.

## Refuted

3 candidate findings dropped: (1) the stage hash maps `Inf`, `-Inf`, and
`NaN` settings to the same JSON `null`; no allowed setting value changes
results that way (`dropped_margin_db` rejects `NaN`); (2) a failed move
during restore could leave earlier files moved; the only workbook in use
holds one file; (3) `split_files` globbing another state list's files;
the joined state tag (two-letter codes run together) doesn't produce overlapping names.
