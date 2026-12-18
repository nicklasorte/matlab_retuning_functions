# Shared helpers (src/basic)

Twelve small helpers that the legacy GA chain calls: progress messages
(`disp_progress`, `disp_progress_in_parfor`, `disp_TextArea_PastText`),
file checks with retries (`simple_persistent_var_exist`,
`persisent_file_exist_app`, `persistent_var_exist_with_corruption`,
`persistent_delete_rev1`), a toolbox check (`check_ml_toolbox`), a pool
start (`start_parpool_poolsize_app`), a parfor waitbar
(`ParForWaitbarCreateMH_time`, `ParForWaitbarProgressMH_time`), and a
server status file (`server_status_rev2`).

They are copied unchanged, at the versions the legacy GA chain was written
against, so that chain and its parity tests behave exactly as before.
They don't follow this repo's MATLAB rules (no `arguments` blocks, some
unbounded retries, names kept as they are, including the misspelled
`persisent_file_exist_app`). New code shouldn't call them; it uses the
functions in `src/pipeline` and `src/optimize`.

`server_status_rev2` writes a status file to `Z:\MATLAB\Server_Status`,
and only in a compiled app with server status turned on.

Tests: `tests/test_basic_helpers_rev1.m`.
