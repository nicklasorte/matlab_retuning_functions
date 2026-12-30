# matlab_retuning_functions

Generic MATLAB code for radar frequency retuning: the whole pipeline from
a GMF Excel file to frequency plans, the step 3 solvers (exact search and a
genetic algorithm (GA)) that assign new frequencies so that every pair of
radars meets its required frequency separation, and the code that runs the
GA on many servers at once.

This repo is public. It holds code, tests, and made-up test data only: no
GMF data, no study inputs, and no results.

## Run the whole pipeline

A run is one folder named `rev<N>` (for example `C:\retune\rev2`) that
holds the two Excel files that aren't in this repo, named for the rev:

- `gmf_rev<N>.xlsx`: the GMF pull.
- `inputs_rev<N>.xlsx`: the inputs workbook, one sheet per input:
  `radar_systems`, `tx_emission_masks`, `rx_selectivity`, `pair_inputs`,
  `run_settings`, `gmf_equipment_map` (link budget configuration),
  `ga_settings` (phases and bands), `pipeline_settings` (every row that
  `retune_pipeline_settings_rev1` lists), `gmf_exclusions`, and
  `gmf_shared_locations` (GMF review lists).

The rev folder gets the outputs, the stage records, and a run log. By
default the downloaded code (`external`) and the path loss and gain caches
(`retune_cache`) go there too, and terrain tiles go to the machine-wide
matlab_itm cache (`C:\propagation_cache\matlab_itm` on Windows,
`~/.matlab_itm` elsewhere). The code, cache, and terrain folders can each
be moved and shared by every rev (settings below). Caches are keyed by
their inputs, so a new rev reuses every path it shares with an earlier one.

**The easiest way: one file and your two Excel files.** Download only
[`init_retune_starter_rev1.m`](https://github.com/nicklasorte/matlab_retuning_functions/blob/main/init_retune_starter_rev1.m),
put it in a folder with the GMF pull, the inputs workbook, and (to skip
terrain) the run's path loss workbook, and press Run. The names at the top
are the files of the run it repeats; change them for other files. The Excel
files aren't in this repo. It downloads the code
(`start_retune_rev1.m` first, then this repo and the repos it uses), checks
the workbook, and makes `runs/rev<N>` for you. With the names set to `''`, it runs a
small made-up example that needs no terrain and no Python
(`examples/make_retune_example_rev1.m`). `check_only=true` stops after the
checks. It needs Mapping Toolbox and Signal Processing Toolbox; Parallel
Computing Toolbox only with `workers` above 0. An inputs workbook that sets
`step3_engine` to `cpsat` also needs Python 3 with `ortools`. It runs the
code commit in `version` (`'main'` for the newest).

To make the rev folder yourself, or to run at a pinned commit, do the
following instead.

**With MATLAB R2025b** (Mapping, Parallel Computing, and Signal Processing
toolboxes, and access to GitHub):

1. Download only
   [`run_retune_rev1.m`](https://github.com/nicklasorte/matlab_retuning_functions/blob/main/run_retune_rev1.m).
1. Set the settings at the top:

   | Setting | What it sets |
   | --- | --- |
   | `rev_folder` | The rev folder |
   | `states` | `"all"`, or two-letter states (`"CA,NV"`) |
   | `workers` | Parallel pool size; 0 for none |
   | `code_folder` | Where the code repos are downloaded; `""` for `<rev_folder>\external` |
   | `terrain_folder` | Where terrain tiles go; `""` for the matlab_itm cache |
   | `cache_folder` | Path loss and gain caches, shareable by every rev; `""` for `<rev_folder>\retune_cache` |
   | `pipeline_ref` | The pipeline code commit; `"main"` for the newest |

1. Run it. It downloads this repo at `pipeline_ref`, and the pipeline
   downloads the other code repos at their pinned commits
   (`config/pipeline_dependencies_rev1.csv`). A repo already at its pin
   isn't downloaded or opened again: its commit is read from its `.git`
   files, which is fast on a network drive.

**With only the MATLAB Runtime** (a server), use the compiled app:

1. On a Windows computer with MATLAB R2025b and MATLAB Compiler, run
   `app/make_app_bundle_rev1.m`. It gathers everything the app needs in one
   folder (`build/retune_app_bundle_rev1`, and a zip). In that folder, run
   `compile_retune_app` to build `build\app\retune_app.exe`.
1. On the server, run `retune_app.exe` for a window, or
   `retune_app.exe <rev_folder> <states> <workers>` from a command line.

The stages (`src/pipeline/retune_pipeline_rev1.m`):

| Stage | Function | Output in the rev folder |
| --- | --- | --- |
| 1 | `retune_step1_clean_gmf_rev1` | `step1/clean_gmf_rev<rev>.csv` |
| 2a | `retune_step2_pathloss_rev1`: pair screen and ITM path loss | `step2/step2_pathloss_*.csv` |
| 2b | `retune_step2_gain_rev1`: mutual antenna gain | `step2/step2_mag_*.csv` |
| 2c | `retune_step2_sync_gain_rev1`: worst-case gain for radars that rotate in step | `step2/step2_mag_*_<variant>.csv` |
| 2d, 2e | `retune_step2_link_budget_rev1`: required separation per directed pair, and the optional-separation pairs | `step2/link_budget_*.csv` |
| 3 | `retune_step3_staged_rev1` and `retune_step3_unblock_rev1`: two steps solved together; blockers added in rounds | `step3/<run>/plan_*.csv`, `kept_*.csv` |
| 4 | `retune_workbook_rev1` (off unless the setting `workbook_plans` is on): Excel workbook of the link budget and the plans' frequencies | `workbook/link_budget_and_frequencies_*.xlsx` |

Every study value comes from the inputs workbook; the code has no study
defaults, and a missing setting stops the run. Each stage records a hash
of its inputs and is skipped on a rerun when nothing changed. Path loss and
gain tables are cached in `retune_cache`, so a rerun computes only new
paths.

### Band edges and listed pairs

Optional CP-SAT settings keep a radar's whole fundamental inside a band, not
only its center frequency (family `atc_family`):

- `atc_emission_band_mhz` (`lo-hi`) and `atc_edge_att_db`: the fundamental
  ends where the emission curve is that many dB down. Each radar type gets a
  lowest and highest channel (`atc_channel_range_rev1`), and a radar outside
  the band today must leave, like a core record. `check_atc_edges_rev1` checks
  the final plan on the curves and stops the run if a radar other than a core
  record left in place is outside.
- `todays_separation_pairs` (`id1|id2;id3|id4`): pairs of radars that need at
  most the separation they have today.

### Scenarios that reuse each other

Stage 2s (`retune_scenarios_rev1`) runs a sheet of scenarios, one solve
each. A scenario can name a `looser` scenario: one whose problem it
tightens, such as a lower separation ceiling for a higher one. The looser
scenario runs first, and the tighter one reuses it in two ways
(`retune_step3_cpsat_rev1`, `neighbor_dir`):

- Its plans become solver hints, which change only how fast a plan is
  found. Tied plans can differ from a run without hints.
- When the tighter problem is nested in the looser one
  (`cpsat_nesting_rev1`: same records and goals, candidate ranges inside,
  every row at least as large, every goal penalty at least as large), the
  looser problem's proven goal bounds go to the solver, which can then stop
  a goal as soon as it reaches the bound. If the looser problem was proven
  to have no plan, the tighter one stops without solving
  (`retune:cpsatImpliedInfeasible`). For the two-stage baseline, only the
  first stage can be nested: the second stage depends on the first stage's
  plan.

Every scenario's settings, and the link budget case its margin or `lb_case`
needs, are checked before step 1 (`check_scenarios_rev1`), not after path
loss. A scenario's own `margin_case` is run too.

A scenario with no plan (proven infeasible, implied infeasible, or none in
the time limit) is a result in the summary, not a failure
(`scenario_status_rev1`).

### Stage workbooks: skip path loss with one Excel file

A stage workbook holds only the least data a stage needs to skip its
expensive part (Nick, December 15, 2026). Today that is stage 2a: path loss
needs terrain and hours of ITM runs, so it saves
`stage_2a_pathloss_<rev folder>.xlsx` in the rev folder with one row per
ITM path: transmitter and receiver serial, path loss, and the two takeoff
angles (`step2_itm_pathloss_<run>.csv`, 17 significant digits). Every other
stage is cheap to recompute from the two input workbooks and keeps no
workbook.

Before it computes path loss, the pipeline looks for that workbook. If it
was made with the same inputs (GMF file, inputs workbook, settings, and
code), the stage runs with the stored values in place of terrain and ITM,
and gives the same outputs. A path the workbook lacks stops the run.

To let someone run without terrain, send `gmf_rev<N>.xlsx`,
`inputs_rev<N>.xlsx`, and `stage_2a_pathloss_rev<N>.xlsx`. They put all
three in a folder with the same name (`rev<N>`), use the same
`pipeline_ref`, and run `run_retune_rev1.m`. The input hash ignores where
the cache is kept, path separators, and Windows or Mac line endings. A
workbook made from source code doesn't match the compiled app, which
hashes its build commits instead of the code files. The workbook holds
GMF data: share it only with people who may have the GMF pull.

## Separation against distance (stage 2h)

With the pipeline setting `sep_distance_pairs` (for example
`A>A;A>B;B>A`, transmitter family > receiver family), the pipeline runs
stage 2h after the link budget: `retune_sep_distance_rev1` reads the
link budget's evaluated pairs once and, for each family pair, bins the
directed record pairs by distance and reports the chosen percentile of
the calculated separation per bin, plus a table made never to rise with
distance. It writes `step2/sep_distance/`: a CSV and a figure (scatter
and table) per family pair, a summary CSV, and one figure with every
pair's table line. With a margin, it also writes the summary and that
figure without the margin pairs (`_nomargin`). Settings: `sep_distance_bin_km`,
`sep_distance_max_km`, `sep_distance_pct`, `sep_distance_ceiling_mhz`,
`sep_distance_unsolvable_mhz`, and optional `sep_distance_margin_mhz`
(margin pairs of the CP-SAT margin case count at that separation). The
per-bin statistics are vectorized (`group_prctile_rev1` gives the same
values as `prctile` per bin with one sort).

## Does the plan meet the I/N criterion (stage 3i)

Step 3's separation check compares the plan with the separations the
solver was given. A ceiling, or a cap at today's separation, lowers some of
those, so a plan can pass that check and still exceed the I/N criterion.
Stage 3i (`retune_plan_interference_rev1`, `plan_interference_check_rev1`)
computes the single-entry I/N of every ordered radar pair at the planned
frequencies and compares it with the criterion and with today's worst
record pair. It adds an `interference check` line to the run and pipeline
summaries and writes these files beside the plan:

- `plan_interference_<run>.csv`: each radar pair above the criterion, by
  how much, whether it's better or worse than today, and why
- `plan_interference_radars_<run>.csv`: every receiving radar
- `plan_interference_summary_<run>.csv`: the counts

Scenarios get the same files, and `scenarios_summary.csv` gets the
`i_n_*` columns. The check reports; it never stops a run.

## Aggregate interference at every radar

`retune_plan_aggregate_rev1` (file wrapper) and `plan_aggregate_check_rev1`
add the interference of every other radar at each receiving radar, at a
finished plan's frequencies, and compare the sum with a level that the
caller gives. Both reuse the saved path loss (any saved reliability) and
the link budget's evaluated pairs, so no propagation runs. The caller also
gives the FDR curves and each radar type's duty cycle.

- `aggregate_db` adds peak powers, as if every pulse overlapped.
  `aggregate_average_db` lowers each interferer by its duty cycle first.
- Each pair keeps the link budget's own antenna coupling, as if every
  interferer reached it at once, so each sum is a high estimate.
- Pairs outside the link budget's screen aren't in the sum; the summary counts
  them.
- An interferer with two frequencies counts once, at its worse one. Of
  radars that share a `not_simultaneous_group`, only the strongest counts.

It writes `plan_aggregate_radars_<run>.csv` (every receiving radar: the
largest interferer, the sum, how many interferers make 90 percent of it,
today's value with every record and with only the records the plan keeps,
and the five largest contributors) and
`plan_aggregate_summary_<run>.csv`. It reports only and never changes a plan.
The pipeline doesn't call it.

`aggregate_rotation_rev1` replaces the fixed coupling with one pointing of
the receiving antenna at a time. Each Monte Carlo draw points every
interfering antenna, sweeps the receiving antenna around the circle, and adds
the interference at each azimuth. Antennas that rotate in step keep a drawn
offset from each other through the sweep; the others are drawn on their own.
The result is the share of time that each radar is above the level, and the
azimuths where it happens. It needs the antenna models of
`mutual_antenna_gain`, and takes its random numbers from a function that the
caller gives, such as `mc_draw_uniform_rev1` of `matlab_aggregate`. It's a
check only: it makes no list of transmitters to turn off.

## Link budget and frequency workbook (stage 4)

With the pipeline setting `workbook_plans` (for example `Base plan=final;Two
frequencies=S1`), the pipeline writes one Excel workbook after the plan and
the summary:

- `Link budget`: one row per transmitter and receiver record above
  `workbook_screen_in_db` I/N on one channel, with both locations and
  frequencies, every link budget term, the takeoff angle at each end
  (degrees above horizontal), and the calculated, ceiling, hybrid
  and margin separations. The hybrid separation is the one the plan was
  solved with (`gmf_cap`, `gmf_cap_from_mhz`). Two radars at one place have
  a separation but no I/N; their rows are last.
- One sheet per plan (`final`, or a scenario of the scenarios sheet): the
  frequency today and in the plan of every step 1 record, and whether it is
  retuned, stays, or is released.

It needs `workbook_groups` (the group names shown), `workbook_margin_mhz`,
and optionally `workbook_page_header`. Every plan shown must use the
baseline's separation rule, and a margin plan's link budget case must be at
`workbook_screen_in_db`; `check_workbook_settings_rev1` stops the run before
step 1 otherwise, and a record with no group name stops it before path loss.
The `workbook_*` rows aren't part of the step 3 hash, so changing them on a
finished run writes the workbook again without solving again. The step stops unless its separations and margin pairs
equal the ones each plan was solved with
(`check_workbook_against_plan_rev1`). To build a workbook from a finished
run, call `retune_workbook_rev1`. The workbook holds GMF data: share it only
with people who may have the GMF pull.

## What goes here

| Folder | Contents |
| --- | --- |
| `run_retune_rev1.m` | Runs the whole pipeline on a rev folder; the only file to download |
| `app/` | The server app (window or command line), the one-folder bundle, and its compile script |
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
