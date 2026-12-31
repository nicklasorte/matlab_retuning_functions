function s = retune_pipeline_settings_rev1(app, file)
%retune_pipeline_settings_rev1  Read and check the pipeline settings sheet (setting, value).
%
%   s = retune_pipeline_settings_rev1(app, file) reads the settings CSV
%   (read_ga_settings_rev1: every value as text) and returns a struct.
%   Every setting below is required; there are no defaults in code.
%
%   Numbers (Inf and NaN allowed where noted):
%     separation_ceiling_mhz  ceiling on every required separation (Inf: none)
%     optional_in_db          I/N for the optional-separation pairs (NaN: none)
%     optional_separation_mhz optional separation given where the plan can
%     sync_off_axis_lo_deg, sync_off_axis_hi_deg  off-axis range for radars
%                             that rotate in step (s.sync_off_axis_deg)
%     max_blocker_rounds      rounds of adding blockers to step 1
%     dropped_margin_db       margin for the dropped-pair terrain check
%     gain_el_step_deg, gain_el_round_deg, gain_el_pad_deg  gain-table grid
%     sync_check_dbi          expected synchronized gain check (NaN: skip)
%   Text:
%     step1_phase, step2_phase, unblock_phase  phase names in the GA settings
%     nexrad_pattern          antenna pattern key for "nexrad" gain models
%     sync_variant            file suffix of the synchronized gain
%     sync_check_type         radar type of the synchronized gain check
%     lb_in_kind, lb_notes    text written on every link budget row
%   Lists (";" between items):
%     blocker_radar_types     radar types that may move as blockers
%     blocker_band_phases     family=phase: a blocker of that family moves
%                             into that phase's band (s.blocker_families,
%                             s.blocker_phases)
%     whatif_bands_mhz        lo-hi bands tried for a stuck radar (cell)
%     gain_models             radar type=antenna model (s.gain_types,
%                             s.gain_models); model@dBi sets the peak
%                             gain, for a type that isn't in
%                             sync_radar_types
%     sync_radar_types        radar types that rotate in step
%   Optional (the only setting that may be absent, so earlier inputs
%   workbooks still run):
%     replace_radar_types     from=to items: step 1 records of type "from"
%                             are modeled as type "to" (a replacement
%                             scenario; s.replace_from, s.replace_to).
%                             "type@text=to" takes only the records whose
%                             equipment name holds text.
%                             "none" or absent: no replacement.
%     stop_after_step         2: stop after step 2 (link budget and the
%                             2f baseline; no plan); 3 or absent: run
%                             every step (s.stop_after_step)
%     baseline_bands_mhz      lo-hi bands for the step 2f baseline at
%                             today's frequencies; absent or "none": no
%                             step 2f (s.baseline_bands, "" when off)
%     baseline_criteria       ";" list of criteria for step 2f: "pair"
%                             (pair_inputs) or numbers in dB
%                             (s.baseline_criteria)
%     max_ant_height_m        upper bound on step 1 antenna heights after
%                             overrides, m, above 0 (absent: Inf, no bound)
%     merge_half_mhz_pairs    true or false: step 1 counts records filed at
%                             f-0.5 and f+0.5 MHz at one site as one
%                             channel at f (absent: false)
%     run_cases               all (absent: every case of the link_budget_cases
%                             sheet), needed (the cases the scenarios and
%                             the margin name), or none; stage 2a runs the
%                             union screen of those cases with every
%                             reliability of the sheet, and 2g reuses it
%     merge_pair_mhz          above 0: step 1 counts two records of a radar
%                             type in merge_pair_types at one site filed
%                             this many MHz apart as one channel, the lower
%                             kept (absent: 0, off)
%     merge_pair_types        radar types for merge_pair_mhz, ";" separated
%     step3_engine            exact (the staged exact search with blocker
%                             rounds) or cpsat (one CP-SAT solve under the
%                             inputs sheet cpsat_settings) (absent: exact)
%     near_agency_km          step 1 stops on two records of one family
%                             from different agencies closer than this, km,
%                             at least 0 (absent: 0, no check)
%     near_all_agencies       true or false: the near_agency_km check also
%                             pairs records of one agency at different
%                             sites (absent: false)
%     run_scenarios           true or false: after the link budget, solve
%                             every row of the inputs sheet scenarios with
%                             CP-SAT (retune_scenarios_rev1; step3/
%                             scenarios/) (absent: false)
%     sep_distance_pairs      after the link budget, separation against
%                             distance for these transmitter>receiver
%                             family pairs, ";" separated (for example
%                             NEXRAD>NEXRAD;ATC>NEXRAD); absent or "none":
%                             off (s.sep_distance_tx, s.sep_distance_rx).
%                             When on, these rows are required too:
%     sep_distance_bin_km     bin width, km, above 0
%     sep_distance_max_km     last finite bin edge, km (a multiple of the
%                             bin width; one more bin from there to Inf)
%     sep_distance_pct        percentile, 0 to 100
%     sep_distance_ceiling_mhz  cap on every separation (Inf: none)
%     sep_distance_unsolvable_mhz  separation counted for a pair no
%                             separation protects (above 0; the cap
%                             applies to it too)
%     sep_distance_margin_mhz optional, at or above 0 (absent: 0, off):
%                             margin pairs of the CP-SAT margin case
%                             (cpsat setting margin_case, a stage 2g case)
%                             count at this separation
%
%     workbook_plans          after the plan, write an Excel workbook with
%                             the link budget pairs and one frequency sheet
%                             per item: "sheet name=final" (the final plan)
%                             or "sheet name=<scenario>" (a row of the
%                             scenarios sheet), ";" separated; absent or
%                             "none": off (s.workbook_sheets,
%                             s.workbook_plans). When on, these rows are
%                             required too:
%     workbook_screen_in_db   only pairs above this I/N on one channel get
%                             a row; with a margin plan, the margin's I/N
%                             (check_workbook_settings_rev1 checks the
%                             workbook_* rows together with the plans)
%     workbook_margin_mhz     separation shown for a margin pair, at least 0
%     workbook_groups         "family/agency=group name" items, first match
%                             wins, "*" for any agency (s.workbook_groups)
%     workbook_page_header    optional: text at the top of printed pages
%
%     histogram_split         optional: ATC radar types drawn as their own
%                             group in every plan histogram,
%                             "label=type|type" (absent or "none": one ATC
%                             group)
%
%   Errors: retune:pipelineSettings (a missing row, a number that isn't
%   one, a badly formed list).
%
%   Built-ins: split, strtrim, str2double.

arguments
    app
    file (1, 1) string
end

T = read_ga_settings_rev1(app, file);
T.setting = strtrim(T.setting);
T.value = strtrim(fillmissing(T.value, "constant", ""));
numbers = ["separation_ceiling_mhz", "optional_in_db", "optional_separation_mhz", "sync_off_axis_lo_deg", ...
    "sync_off_axis_hi_deg", "max_blocker_rounds", "dropped_margin_db", "gain_el_step_deg", "gain_el_round_deg", ...
    "gain_el_pad_deg", "sync_check_dbi"];
texts = ["step1_phase", "step2_phase", "unblock_phase", "nexrad_pattern", "sync_variant", "sync_check_type", ...
    "lb_in_kind", "lb_notes"];
lists = ["blocker_radar_types", "blocker_band_phases", "whatif_bands_mhz", "gain_models", "sync_radar_types"];
missing = setdiff([numbers, texts, lists], T.setting, "stable");
if ~isempty(missing)
    error("retune:pipelineSettings", "%s is missing these settings: %s.", file, strjoin(missing, ", "));
end
get = @(name) T.value(T.setting == name);

s = struct();
for name = numbers
    v = get(name);
    x = str2double(v);
    if isnan(x) && lower(v) ~= "nan"
        error("retune:pipelineSettings", "Setting %s isn't a number: %s.", name, v);
    end
    s.(name) = x;
end
for name = texts
    s.(name) = get(name);
end
s.sync_off_axis_deg = [s.sync_off_axis_lo_deg, s.sync_off_axis_hi_deg];
s.blocker_radar_types = items(get("blocker_radar_types"), "blocker_radar_types");
s.sync_radar_types = items(get("sync_radar_types"), "sync_radar_types");
[s.blocker_families, s.blocker_phases] = pairs(get("blocker_band_phases"), "blocker_band_phases");
[s.gain_types, s.gain_models] = pairs(get("gain_models"), "gain_models");
own_peak = s.gain_types(contains(s.gain_models, "@"));
if any(ismember(own_peak, s.sync_radar_types))
    error("retune:pipelineSettings", "A gain model with its own peak (model@dBi) isn't available for a type in sync_radar_types: %s.", ...
        strjoin(intersect(own_peak, s.sync_radar_types), ", "));
end
s.replace_from = strings(0, 1);
s.replace_to = strings(0, 1);
if any(T.setting == "replace_radar_types") && lower(get("replace_radar_types")) ~= "none"
    [s.replace_from, s.replace_to] = pairs(get("replace_radar_types"), "replace_radar_types");
end
s.stop_after_step = 3;
if any(T.setting == "stop_after_step")
    s.stop_after_step = str2double(get("stop_after_step"));
    if ~ismember(s.stop_after_step, [2 3])
        error("retune:pipelineSettings", "stop_after_step must be 2 or 3.");
    end
end
s.max_ant_height_m = Inf;
if any(T.setting == "max_ant_height_m")
    s.max_ant_height_m = str2double(get("max_ant_height_m"));
    if ~(s.max_ant_height_m > 0)
        error("retune:pipelineSettings", "max_ant_height_m must be a number above 0 (got %s).", get("max_ant_height_m"));
    end
end
s.merge_half_mhz_pairs = false;
if any(T.setting == "merge_half_mhz_pairs")
    v = lower(get("merge_half_mhz_pairs"));
    if ~ismember(v, ["true", "false"])
        error("retune:pipelineSettings", "merge_half_mhz_pairs must be true or false (got %s).", get("merge_half_mhz_pairs"));
    end
    s.merge_half_mhz_pairs = v == "true";
end
s.run_cases = "all";
if any(T.setting == "run_cases")
    s.run_cases = lower(strtrim(get("run_cases")));
    if ~ismember(s.run_cases, ["all", "needed", "none"])
        error("retune:pipelineSettings", "run_cases must be all, needed, or none (got %s).", get("run_cases"));
    end
end
s.merge_pair_mhz = 0;
s.merge_pair_types = string.empty(1, 0);
if any(T.setting == "merge_pair_mhz")
    s.merge_pair_mhz = str2double(get("merge_pair_mhz"));
    if isnan(s.merge_pair_mhz) || s.merge_pair_mhz < 0
        error("retune:pipelineSettings", "merge_pair_mhz must be a number at or above 0 (got %s).", get("merge_pair_mhz"));
    end
end
if any(T.setting == "merge_pair_types")
    v = strtrim(split(get("merge_pair_types"), ";"))';
    s.merge_pair_types = v(v ~= "");
end
if s.merge_pair_mhz > 0 && isempty(s.merge_pair_types)
    error("retune:pipelineSettings", "merge_pair_mhz needs merge_pair_types (the radar types it applies to, ; separated).");
end
s.step3_engine = "exact";
if any(T.setting == "step3_engine")
    s.step3_engine = strtrim(get("step3_engine"));
    if ~ismember(s.step3_engine, ["exact", "cpsat"])
        error("retune:pipelineSettings", "step3_engine must be exact or cpsat (got %s).", s.step3_engine);
    end
end
s.sep_distance_tx = strings(0, 1);
s.sep_distance_rx = strings(0, 1);
if any(T.setting == "sep_distance_pairs") && lower(get("sep_distance_pairs")) ~= "none"
    it = strtrim(split(get("sep_distance_pairs"), ";"));
    it = it(it ~= "");
    ok = ~isempty(it) && all(count(it, ">") == 1);
    if ok
        tr = split(it, ">", 2);
        ok = all(strtrim(tr(:)) ~= "");
    end
    if ~ok
        error("retune:pipelineSettings", "sep_distance_pairs must be TX>RX items, ; separated (got %s).", get("sep_distance_pairs"));
    end
    s.sep_distance_tx = strtrim(tr(:, 1));
    s.sep_distance_rx = strtrim(tr(:, 2));
    need = ["sep_distance_bin_km", "sep_distance_max_km", "sep_distance_pct", "sep_distance_ceiling_mhz", "sep_distance_unsolvable_mhz"];
    miss = setdiff(need, T.setting, "stable");
    if ~isempty(miss)
        error("retune:pipelineSettings", "sep_distance_pairs needs these settings too: %s.", strjoin(miss, ", "));
    end
    for name = need
        x = str2double(get(name));
        if isnan(x)
            error("retune:pipelineSettings", "Setting %s isn't a number: %s.", name, get(name));
        end
        s.(name) = x;
    end
    if ~(s.sep_distance_bin_km > 0) || ~isfinite(s.sep_distance_max_km) || s.sep_distance_max_km < s.sep_distance_bin_km ...
            || abs(s.sep_distance_max_km / s.sep_distance_bin_km - round(s.sep_distance_max_km / s.sep_distance_bin_km)) > 1e-9
        error("retune:pipelineSettings", "sep_distance_max_km must be a finite multiple of sep_distance_bin_km (above 0).");
    end
    if s.sep_distance_pct < 0 || s.sep_distance_pct > 100 || ~(s.sep_distance_ceiling_mhz > 0) || ~(s.sep_distance_unsolvable_mhz > 0) ...
            || ~isfinite(s.sep_distance_unsolvable_mhz)
        error("retune:pipelineSettings", "sep_distance_pct must be 0 to 100, and the ceiling and unsolvable separations above 0 (unsolvable finite).");
    end
    s.sep_distance_margin_mhz = 0;
    if any(T.setting == "sep_distance_margin_mhz")
        s.sep_distance_margin_mhz = str2double(get("sep_distance_margin_mhz"));
        if ~(s.sep_distance_margin_mhz >= 0) || ~isfinite(s.sep_distance_margin_mhz)
            error("retune:pipelineSettings", "sep_distance_margin_mhz must be a number at or above 0.");
        end
    end
end
s.run_scenarios = false;
if any(T.setting == "run_scenarios")
    v = lower(strtrim(get("run_scenarios")));
    if ~ismember(v, ["true", "false"])
        error("retune:pipelineSettings", "run_scenarios must be true or false (got %s).", v);
    end
    s.run_scenarios = v == "true";
end
s.near_agency_km = 0;
if any(T.setting == "near_agency_km")
    s.near_agency_km = str2double(get("near_agency_km"));
    if ~(s.near_agency_km >= 0)
        error("retune:pipelineSettings", "near_agency_km must be a number at least 0 (got %s).", get("near_agency_km"));
    end
end
s.near_all_agencies = false;
if any(T.setting == "near_all_agencies")
    v = lower(get("near_all_agencies"));
    if ~ismember(v, ["true", "false"])
        error("retune:pipelineSettings", "near_all_agencies must be true or false (got %s).", v);
    end
    s.near_all_agencies = v == "true";
end
s.baseline_bands = "";
s.baseline_criteria = "";
if any(T.setting == "baseline_bands_mhz") && lower(get("baseline_bands_mhz")) ~= "none"
    if ~any(T.setting == "baseline_criteria")
        error("retune:pipelineSettings", "baseline_bands_mhz needs a baseline_criteria row.");
    end
    s.baseline_bands = get("baseline_bands_mhz");
    s.baseline_criteria = get("baseline_criteria");
end
s.workbook_sheets = strings(0, 1);
s.workbook_plans = strings(0, 1);
if any(T.setting == "workbook_plans") && lower(get("workbook_plans")) ~= "none"
    need = ["workbook_screen_in_db", "workbook_margin_mhz", "workbook_groups"];
    miss = setdiff(need, T.setting, "stable");
    if ~isempty(miss)
        error("retune:pipelineSettings", "workbook_plans needs these settings too: %s.", strjoin(miss, ", "));
    end
    [s.workbook_sheets, s.workbook_plans] = pairs(get("workbook_plans"), "workbook_plans");
    s.workbook_screen_in_db = str2double(get("workbook_screen_in_db"));
    s.workbook_margin_mhz = str2double(get("workbook_margin_mhz"));
    if ~isfinite(s.workbook_screen_in_db) || ~isfinite(s.workbook_margin_mhz) || s.workbook_margin_mhz < 0
        error("retune:pipelineSettings", "workbook_screen_in_db must be a number, and workbook_margin_mhz a number at or above 0.");
    end
    [g1, g2] = pairs(get("workbook_groups"), "workbook_groups");
    s.workbook_groups = [g1, g2];
    s.workbook_page_header = "";
    if any(T.setting == "workbook_page_header")
        s.workbook_page_header = get("workbook_page_header");
    end
end
s.histogram_split = "";
if any(T.setting == "histogram_split") && lower(get("histogram_split")) ~= "none"
    s.histogram_split = get("histogram_split");
    try
        split_histogram_group_rev1(app, s.histogram_split);
    catch e
        error("retune:pipelineSettings", "Setting histogram_split: %s", e.message);
    end
end
b = items(get("whatif_bands_mhz"), "whatif_bands_mhz");
s.whatif_bands_mhz = cell(numel(b), 1);
for k = 1:numel(b)    % a few bands; built-ins considered: split and str2double parse each one
    lohi = str2double(split(b(k), "-"));
    if numel(lohi) ~= 2 || any(isnan(lohi)) || lohi(2) < lohi(1)
        error("retune:pipelineSettings", "whatif_bands_mhz needs lo-hi bands; got %s.", b(k));
    end
    s.whatif_bands_mhz{k} = (lohi(1):lohi(2))';
end
end

function v = items(text, name)
v = strtrim(split(text, ";"));
v = v(v ~= "");
if isempty(v)
    error("retune:pipelineSettings", "Setting %s lists nothing.", name);
end
end

function [a, b] = pairs(text, name)
v = items(text, name);
a = strings(numel(v), 1);
b = strings(numel(v), 1);
for k = 1:numel(v)    % a few pairs; built-ins considered: split parses each one
    ab = strtrim(split(v(k), "="));
    if numel(ab) ~= 2 || any(ab == "")
        error("retune:pipelineSettings", "Setting %s needs key=value items; got %s.", name, v(k));
    end
    a(k) = ab(1);
    b(k) = ab(2);
end
end
