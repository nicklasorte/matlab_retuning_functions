function c = read_cpsat_settings_rev1(app, csv_file)
%read_cpsat_settings_rev1  Settings of the CP-SAT step 3 (one row per setting).
%
%   c = read_cpsat_settings_rev1(app, csv_file) reads a table with columns
%   setting and value and returns a struct. Every study value comes from
%   the file: there are no defaults here. Bands are written "lo-hi" in MHz.
%
%   Required settings
%     atc_family, nexrad_family     family names in the step 1 table
%     single_freq_atc               true: each ATC radar keeps one record
%     keep_rule                     lowest_in_band (the lowest record in
%                                   keep_band_mhz, else the lowest) or
%                                   keep_existing (the highest record at or
%                                   above the top of keep_band_mhz stays put)
%     keep_band_mhz                 band of keep_rule
%     release_first                 true: released records bind nothing
%     move_all_atc                  true: every ATC record may move
%     add_nexrad_band_mhz           NEXRAD records here move in step 1 too
%     core_band_mhz                 records here today must leave it
%     waterfall                     true: ATC in waterfall_band_mhz may move
%     waterfall_band_mhz
%     atc_band_mhz, nexrad_band_mhz candidate bands
%     avoid_below_mhz               ATC below this is avoided
%     bonus_at_mhz                  NEXRAD at or above this earns w_bonus
%     w_core, w_bonus, w_below      first-goal weights (checked to rank)
%     hybrid                        true: ATC records above a radar's lowest
%                                   are optional (w_core_hybrid, w_keep_hybrid)
%     w_core_hybrid, w_keep_hybrid
%     step_order                    none, atc_first, or nexrad_first
%     must_move_optional            true: optional movers must move
%     goal2                         none or guard_nex_top
%     nexrad_soft_top_mhz, w2_atc_guard, w2_nexrad_above,
%     w2_nexrad_mhz_above           second goal guard_nex_top
%     mode                          any, sequenced, phased, or ordered
%     seconds, workers, max_rounds  CP-SAT limits
%
%   Optional settings
%     gmf_cap                       record (the link budget's cap at today's
%                                   separation of the two records; also when
%                                   absent) or radar (also cap at today's
%                                   smallest separation between any records
%                                   of the two radars), or radar_kept (as
%                                   radar, skipping pairs of two retired
%                                   records)
%     baseline                      standard (the one solve above; also when
%                                   the row is absent) or
%                                   nexrad_clear_single_move: stage A plans
%                                   the ATC frequencies with every NEXRAD
%                                   clear of the ATC band, then stage B
%                                   moves each NEXRAD once, down toward a
%                                   floor, NEXRAD before ATC
%   Required with baseline nexrad_clear_single_move
%     nc_clear_ref_mhz              a NEXRAD at f limits an ATC record when
%                                   f - r < this (the top of the ATC band)
%     nc_nexrad_band_mhz            stage A NEXRAD band (lo-hi)
%     nc_nexrad_soft_top_mhz        stage A: fewest NEXRAD MHz above this
%     nc_guard_thresholds_mhz       stage A guard band profile: fewest ATC
%                                   below each, in order (";"-separated)
%     nc_floor_mhz                  stage B: NEXRAD band low end, and the
%                                   frequency NEXRAD are pushed toward
%     nc_keep_at_or_below_mhz       stage B: most NEXRAD at or below this first
%     nc_stage_b_mode               stage B mode (phased, ordered, ...)
%
%   Errors: retune:cpsatSettings (missing or bad value).
%
%   Built-ins: detectImportOptions, setvartype, readtable, str2double, split.
arguments
    app %#ok<INUSA> headless-first signature
    csv_file (1, 1) string
end
if ~isfile(csv_file)
    error("retune:cpsatSettings", "Settings file not found: %s", csv_file);
end
io = detectImportOptions(csv_file, Delimiter=",", VariableNamingRule="preserve");
io.VariableNamesLine = 1;    % header on line 1, every column as text (readtable's
io.DataLines = [2 Inf];      % header detection drops a first row whose value is text)
io = setvartype(io, "string");
T = readtable(csv_file, io);
if ~all(ismember(["setting", "value"], string(T.Properties.VariableNames)))
    error("retune:cpsatSettings", "%s needs columns setting and value.", csv_file);
end
get = @(k) value_of(T, k, csv_file);
c = struct();
c.atc_family = get("atc_family");
c.nexrad_family = get("nexrad_family");
c.keep_rule = get("keep_rule");
if ~ismember(c.keep_rule, ["lowest_in_band", "keep_existing"])
    error("retune:cpsatSettings", "keep_rule must be lowest_in_band or keep_existing (got %s).", c.keep_rule);
end
for k = ["single_freq_atc", "release_first", "move_all_atc", "waterfall", "hybrid", "must_move_optional"]
    v = lower(get(k));
    if ~ismember(v, ["true", "false", "1", "0"])
        error("retune:cpsatSettings", "%s must be true or false (got %s).", k, v);
    end
    c.(k) = ismember(v, ["true", "1"]);
end
for k = ["keep_band_mhz", "add_nexrad_band_mhz", "core_band_mhz", "waterfall_band_mhz", "atc_band_mhz", "nexrad_band_mhz"]
    b = str2double(split(get(k), "-"))';
    if numel(b) ~= 2 || any(~isfinite(b)) || b(1) >= b(2)
        error("retune:cpsatSettings", "%s must be lo-hi in MHz (got %s).", k, get(k));
    end
    c.(k) = b;
end
for k = ["avoid_below_mhz", "bonus_at_mhz", "w_core", "w_bonus", "w_below", "w_core_hybrid", "w_keep_hybrid", ...
        "nexrad_soft_top_mhz", "w2_atc_guard", "w2_nexrad_above", "w2_nexrad_mhz_above", "seconds", "workers", "max_rounds"]
    v = str2double(get(k));
    if ~isfinite(v) || v < 0
        error("retune:cpsatSettings", "%s must be a number at least 0 (got %s).", k, get(k));
    end
    c.(k) = v;
end
c.step_order = get("step_order");
if ~ismember(c.step_order, ["none", "atc_first", "nexrad_first"])
    error("retune:cpsatSettings", "step_order must be none, atc_first, or nexrad_first (got %s).", c.step_order);
end
c.goal2 = get("goal2");
if ~ismember(c.goal2, ["none", "guard_nex_top"])
    error("retune:cpsatSettings", "goal2 must be none or guard_nex_top (got %s).", c.goal2);
end
c.mode = get("mode");
if ~ismember(c.mode, ["any", "sequenced", "phased", "ordered"])
    error("retune:cpsatSettings", "mode must be any, sequenced, phased, or ordered (got %s).", c.mode);
end
c.gmf_cap = "record";
if any(strtrim(T.setting) == "gmf_cap")
    c.gmf_cap = get("gmf_cap");
end
if ~ismember(c.gmf_cap, ["record", "radar", "radar_kept"])
    error("retune:cpsatSettings", "gmf_cap must be record, radar, or radar_kept (got %s).", c.gmf_cap);
end
c.baseline = "standard";
if any(strtrim(T.setting) == "baseline")
    c.baseline = get("baseline");
end
if ~ismember(c.baseline, ["standard", "nexrad_clear_single_move"])
    error("retune:cpsatSettings", "baseline must be standard or nexrad_clear_single_move (got %s).", c.baseline);
end
if c.baseline == "nexrad_clear_single_move"
    for k = ["nc_clear_ref_mhz", "nc_nexrad_soft_top_mhz", "nc_floor_mhz", "nc_keep_at_or_below_mhz"]
        v = str2double(get(k));
        if ~isfinite(v) || v < 0
            error("retune:cpsatSettings", "%s must be a number at least 0 (got %s).", k, get(k));
        end
        c.(k) = v;
    end
    b = str2double(split(get("nc_nexrad_band_mhz"), "-"))';
    if numel(b) ~= 2 || any(~isfinite(b)) || b(1) >= b(2)
        error("retune:cpsatSettings", "nc_nexrad_band_mhz must be lo-hi in MHz (got %s).", get("nc_nexrad_band_mhz"));
    end
    c.nc_nexrad_band_mhz = b;
    t = str2double(split(get("nc_guard_thresholds_mhz"), ";"))';
    if isempty(t) || any(~isfinite(t)) || any(diff(t) <= 0)
        error("retune:cpsatSettings", "nc_guard_thresholds_mhz must be increasing numbers separated by "";"" (got %s).", ...
            get("nc_guard_thresholds_mhz"));
    end
    c.nc_guard_thresholds_mhz = t;
    c.nc_stage_b_mode = get("nc_stage_b_mode");
    if ~ismember(c.nc_stage_b_mode, ["any", "sequenced", "phased", "ordered"])
        error("retune:cpsatSettings", "nc_stage_b_mode must be any, sequenced, phased, or ordered (got %s).", c.nc_stage_b_mode);
    end
end
end

function v = value_of(T, k, f)
r = T.value(strtrim(T.setting) == k);
if numel(r) ~= 1 || ismissing(r) || strtrim(r) == ""
    error("retune:cpsatSettings", "%s needs setting %s once.", f, k);
end
v = strtrim(r);
end
