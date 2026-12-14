# matlab_retuning_functions

Generic MATLAB code for radar frequency retuning: the whole pipeline from
a GMF Excel file to frequency plans, the step 3 solvers (exact search and a
genetic algorithm (GA)) that assign new frequencies so that every pair of
radars meets its required frequency separation, and the code that runs the
GA on many servers at once.

This repo is public. It holds code, tests, and made-up test data only: no
GMF data, no study inputs, and no results.

## Run the whole pipeline

You need MATLAB R2025b with the Mapping, Parallel Computing, and
Statistics and Machine Learning toolboxes, access to GitHub, and two Excel
files that aren't in this repo:

- **The GMF pull.**
- **The inputs workbook**, one sheet per input: `radar_systems`,
  `tx_emission_masks`, `rx_selectivity`, `pair_inputs`, `run_settings`,
  `gmf_equipment_map` (link budget configuration), `ga_settings` (phases
  and bands), `pipeline_settings` (every row that
  `retune_pipeline_settings_rev1` lists), `gmf_exclusions`, and
  `gmf_shared_locations` (GMF review lists).

Then:

1. Download only
   [`run_retune_rev1.m`](https://github.com/nicklasorte/matlab_retuning_functions/blob/main/run_retune_rev1.m);
   no clone needed.
1. Set `gmf_xlsx`, `inputs_xlsx`, `rev`, `states`, and `work_folder` at the
   top. `pipeline_ref` picks the pipeline code commit.
1. Run it.

The file downloads this repo into `<work_folder>/external` at
`pipeline_ref`. The pipeline then downloads the other code repos at their pinned commits
(`config/pipeline_dependencies_rev1.csv`) into `<work_folder>/external`,
then runs each stage (`src/pipeline/retune_pipeline_rev1.m`):

| Stage | Function | Output in `<work_folder>/data/rev<rev>/` |
| --- | --- | --- |
| 1 | `retune_step1_clean_gmf_rev1` | `step1/clean_gmf_rev<rev>.csv` |
| 2a | `retune_step2_pathloss_rev1`: pair screen and ITM path loss | `step2/step2_pathloss_*.csv` |
| 2b | `retune_step2_gain_rev1`: mutual antenna gain | `step2/step2_mag_*.csv` |
| 2c | `retune_step2_sync_gain_rev1`: worst-case gain for radars that rotate in step | `step2/step2_mag_*_<variant>.csv` |
| 2d, 2e | `retune_step2_link_budget_rev1`: required separation per directed pair, and the optional-separation pairs | `step2/link_budget_*.csv` |
| 3 | `retune_step3_staged_rev1` and `retune_step3_unblock_rev1`: two steps solved together; blockers added in rounds | `step3/<run>/plan_*.csv`, `kept_*.csv` |

Every study value comes from the inputs workbook; the code has no study
defaults, and a missing setting stops the run. Each stage records a hash
of its inputs and is skipped on a rerun when nothing changed. Path loss and
gain tables are cached in `<work_folder>/data/link_budget/cache`, so a new
GMF pull computes only new paths.

## What goes here

| Folder | Contents |
| --- | --- |
| `run_retune_rev1.m` | Runs the whole pipeline from the two Excel files |
| `src/pipeline/` | The pipeline, its step functions, the settings reader, stage hashes and skipping, and the inputs-workbook reader and writer |
| `config/` | Pinned commits of the code repos the pipeline downloads |
| `src/optimize/` | The phase loader and settings reader; the GA: problem setup from the link budget pairs, seeding, fitness, mutation, selection, population and frequency-hole expansion, fallback, final check, subgroups and stitching |
| `src/server/` | Server runs: one wrapper for the compiled app, random subfolder order with claims in a shared status file, atomic saves, bounded retries, logged seeds |
| `tests/` | Unit tests, a synthetic laydown, and the planted-solution and planted-infeasible tests |

## Input

The link budget CSV from step 2 (`matlab_retuning_linkbudget`): one row per
directed transmitter-receiver record pair with a required separation above
0 MHz; no row means 0 MHz.

## Requirements

MATLAB R2025b with the Parallel Computing Toolbox for parallel and server
runs. The Optimization and Global Optimization toolboxes aren't used.

## Related repos

| Repo | Role |
| --- | --- |
| [matlab_retuning_linkbudget](https://github.com/nicklasorte/matlab_retuning_linkbudget) | Steps 1 and 2: radar table and link budget CSV |
| [matlab_gmf_functions](https://github.com/nicklasorte/matlab_gmf_functions) | GMF reading and cleaning |
