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
end

function v = value_of(T, k, f)
r = T.value(strtrim(T.setting) == k);
if numel(r) ~= 1 || ismissing(r) || strtrim(r) == ""
    error("retune:cpsatSettings", "%s needs setting %s once.", f, k);
end
v = strtrim(r);
end
