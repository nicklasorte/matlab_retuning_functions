# CLAUDE.md — matlab_retuning_functions

Generic MATLAB functions for the radar retuning GA (step 3) and its server
runs. **Public repo.**

## Hard rules

- **No GMF data.** No pulls, extracts, real serials, location keys from
  real records, link budget outputs, or results. `.gitignore` blocks
  `data/`, `.xlsx`, `.xls`, `.mat`, and `external/`; don't force-add them.
- **No study inputs or pre-decisional material.** Study settings, Rev
  folders, and real-data results aren't kept here. Tests use made-up
  radars and made-up link budget pairs.
- **Don't mention private repos** by name, link, or file path in code,
  comments, docs, or commit messages (Nick, December 14, 2026).
- No credentials or API keys.
- Keep functions generic: nothing specific to one band or study.

## Decisions that apply

- Build from Nick's MATLAB GA (newest chain:
  `full_ga_p2p_pop_chunks_expand_node_freq_topfreqrand_rev11` and the
  functions it calls). Don't use the C# tool's code to decide how to assign
  frequencies.
- No crossover; keep every other feature of the MATLAB GA. Crossover is an
  optional experiment only, off by default.
- No inverted channels and no H and V options; one frequency per radar, or
  a pair for two-frequency types.
- Radars switch in any order: every new frequency clears every other
  radar's current and new frequency.
- Simplify the data structures (arrays, not P2P cell arrays) while keeping
  the behavior.

## MATLAB rules

- **Maps (Nick, December 18, 2026: "Don't use plot google map any more. Use the geo plot. Look in the bugsplat repo for how I do it"):** draw maps with `geoplot` (points and lines), `geoplot(geopolyshape(...))` (areas) or `geoscatter`, then `legend`, `geobasemap streets-light` and `saveas` or `exportgraphics`, as the public Generic_Bugsplat repo does (`plot_multi_radial_zones_reli_geoplot_rev5.m`). Never call `plot_google_map`, and never copy it or an API key into a repo.
- MATLAB R2025b. Built-in first; a custom block carries a one-line comment
  naming the built-ins considered. No Optimization or Global Optimization
  Toolbox (`ga`, `intlinprog`, `particleswarm` aren't available).
- `app` is the first argument of every function; `[]` for headless runs.
- `arguments` blocks, `snake_case`, version-suffixed files (`_rev1`),
  `error()` with a `retune:` identifier. Don't edit a superseded revision.
- Randomness from `RandStream("mrg32k3a")` with logged seeds; compiled apps
  draw the seed from the clock and machine name.
- Server code: `isdeployed` checks, `fullfile` paths (Linux servers), atomic
  saves, bounded retries, no GUI calls in workers.
- Every function has tests in `tests/`. Write the test first and show it
  fails. GA changes must pass the planted-solution and planted-infeasible
  tests. Run `runtests("tests")` and `checkcode` on changed files before
  each commit.

## Git

- Work on a branch, then merge finished work to `main` and push without
  asking (Nick, December 14, 2026: "Merge to main always").
