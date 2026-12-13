# matlab_retuning_functions

Generic MATLAB functions for step 3 of radar frequency retuning: the
genetic algorithm (GA) that assigns new frequencies so that every pair of
radars meets its required frequency separation, and the code that runs it
on many servers at once.

This repo is public. It holds code, tests, and made-up test data only: no
GMF data, no study inputs, and no results. The 2.7 GHz study inputs, Rev
folders, and outputs live in the private `general_retuning` repo, which
pulls this repo at a pinned commit.

## What goes here

| Folder | Contents |
| --- | --- |
| `src/optimize/` | The GA: problem setup from the link budget pairs, seeding, fitness, mutation, selection, population and frequency-hole expansion, fallback, final check, subgroups and stitching |
| `src/server/` | Server runs: one wrapper for the compiled app, random subfolder order with claims in a shared status file, atomic saves, bounded retries, logged seeds |
| `tests/` | Unit tests, a synthetic laydown, and the planted-solution and planted-infeasible tests |

The function list, and the old function each one is ported from, are in
`general_retuning` (`docs/REPO_STRUCTURE.md`, sections `src/optimize/` and
`src/server/`, and `docs/GA_PLAN.md`).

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
| [general_retuning](https://github.com/nicklasorte/general_retuning) (private) | Study inputs, scripts, compiled app, outputs |
| [matlab_retuning_linkbudget](https://github.com/nicklasorte/matlab_retuning_linkbudget) | Steps 1 and 2: radar table and link budget CSV |
| [matlab_gmf_functions](https://github.com/nicklasorte/matlab_gmf_functions) | GMF reading and cleaning |
