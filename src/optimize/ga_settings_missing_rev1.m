function missing = ga_settings_missing_rev1(settings, phases)
%GA_SETTINGS_MISSING_REV1 Names that load_ga_phase_inputs_rev1 reads but the GA settings lack.
%   missing = ga_settings_missing_rev1(settings, phases) returns, as a
%   string column, every per-phase setting (for each phase in phases) and
%   every shared setting that load_ga_phase_inputs_rev1 requires and that
%   settings (a table with a setting column) doesn't have. Callers check
%   this before a run starts, so inputs from an older workbook stop the
%   run at once instead of at step 3. The optional <phase>_after setting
%   isn't required.
%
%   Built-ins considered: setdiff (sorts its output; the order here
%   follows the loader's reading order, which ismember keeps).
arguments
    settings table
    phases (1, :) string
end
per = ["move_family", "from_lo_mhz", "from_hi_mhz", "to_lo_mhz", "to_hi_mhz", ...
    "search_order", "optional_from_hi_mhz", "avoid_below_mhz"];
shared = ["raster_mhz", "move_whole_radar", "pop_size", "max_pop_size", "max_iter", ...
    "max_num_no_change", "max_generations_factor"];
need = [reshape((phases(:) + "_" + per)', [], 1); shared(:)];
missing = need(~ismember(need, string(settings.setting)));
if isempty(missing)
    missing = strings(0, 1);
end
end
