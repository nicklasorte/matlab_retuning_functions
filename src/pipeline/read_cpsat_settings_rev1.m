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
%     two_freq_agencies             agency codes (first word of the record id)
%                                   separated by ";", or none (absent: none):
%                                   their ATC radars keep every record under
%                                   single_freq_atc
%     gmf_cap_from_mhz              with gmf_cap radar or radar_kept, cap only
%                                   rows that need at least this many MHz
%                                   (absent or none: every row)
%     atc_emission_band_mhz         none (also when absent) or lo-hi: every ATC
%                                   that moves keeps its fundamental inside
%                                   this band (atc_channel_range_rev1), and an
%                                   ATC record whose fundamental is outside it
%                                   today must leave, like a core record; needs
%                                   release_first with single_freq_atc
%     atc_edge_att_db               required with atc_emission_band_mhz: the
%                                   fundamental ends where the emission curve
%                                   is this many dB down
%     todays_separation_pairs       none (also when absent) or pairs of records,
%                                   "id1|id2" separated by ";": the two radars
%                                   need at most today's smallest separation
%                                   between any of their records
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
%     nexrad_fixed                  false (also when absent) or true: no
%                                   NEXRAD record moves; each keeps its
%                                   current frequency and binds the ATC
%                                   (baseline standard only)
%     first_goal                    off (also when absent) or on: a goal
%                                   level that earns each group's weight
%                                   when all its records clear and none
%                                   waits for another radar (wave 1); the
%                                   groups come from the first_groups_file
%                                   of retune_step3_cpsat_rev1 (mode
%                                   ordered); it comes after every other
%                                   goal except the flexibility goals; needs
%                                   baseline standard and mixed waves
%   Flexibility goals for the switch schedule (cpsat_assign_rev1 levels)
%     flex_goals                    off (also when absent) or
%                                   cross_agency_then_waves: after every
%                                   other goal, fewest switch rules across
%                                   agencies, then fewest switch waves
%                                   (stage A for the two-stage baseline,
%                                   on the ATC movers; mode ordered)
%   Switch waves (switch_waves_rev1)
%     waves_last                    false (also when absent) or true: with
%                                   nexrad_clear_single_move, the fewest
%                                   waves come after the stage B goals too: a
%                                   last solve (cpsat_nc_stage_c_rev1) holds
%                                   every other goal at the plan's value.
%                                   The standard baseline has the waves last
%                                   either way. Needs mixed waves
%     switch_waves_phase_order      false (mixed waves; also when absent) or
%                                   true: every lower-step radar switches
%                                   before any higher-step radar
%   Baseline solver (only the pipeline's baseline step 3; scenarios ignore it)
%     baseline_workers              CP-SAT workers for the baseline (absent:
%                                   workers)
%     baseline_seed                 search seed for the baseline (absent: no
%                                   seed); with one worker the plan repeats
%   Optional best-effort margin (cpsat_margin_rows_rev1)
%     margin_mhz                    0 (off; also when absent) or the margin
%                                   in MHz for pairs at 0 MHz that a
%                                   stricter link budget flags
%     margin_case                   required when margin_mhz > 0: the link
%                                   budget case (link_budget_cases sheet)
%                                   that flags the pairs
%     margin_w                      weight per met pair (default 1)
%     margin_rank                   last (default: after every other goal)
%                                   or before_floor (nexrad_clear_single_move
%                                   stage B: before pushing NEXRAD toward
%                                   nc_floor_mhz) or same_family_first (that
%                                   baseline only). same_family_first ranks
%                                   the pairs by family: ATC to ATC right
%                                   after stage A's NEXRAD-clear goal, before
%                                   the guard band levels; then, in stage B
%                                   and before nc_floor_mhz, NEXRAD to
%                                   NEXRAD, then ATC to NEXRAD; or
%                                   pairs_first (that baseline only): ATC to
%                                   ATC, NEXRAD to NEXRAD, then ATC to
%                                   NEXRAD, all before the guard band levels
%                                   in stage A and before stage B's goals.
%                                   With nexrad_fixed true (one solve),
%                                   same_family_first gives each group of
%                                   pairs a level after the first two goals
%                                   and before first_goal and flex_goals
%     no_working_separation_mhz     separation for a row the link budget
%                                   found unsolvable, used only by a scenario
%                                   with its own ceiling (retune_scenarios_rev1)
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
% Cap only the rows at or above a separation (Nick, December 18, 2026,
% 14:16: "Calculated separation, but cap only the 100 MHz pairs at
% today's separation").
c.gmf_cap_from_mhz = NaN;
if any(strtrim(T.setting) == "gmf_cap_from_mhz") && lower(strtrim(get("gmf_cap_from_mhz"))) ~= "none"
    c.gmf_cap_from_mhz = str2double(get("gmf_cap_from_mhz"));
    if ~(isfinite(c.gmf_cap_from_mhz) && c.gmf_cap_from_mhz > 0)
        error("retune:cpsatSettings", "gmf_cap_from_mhz must be a number above 0 MHz (got %s).", get("gmf_cap_from_mhz"));
    end
    if c.gmf_cap == "record"
        error("retune:cpsatSettings", "gmf_cap_from_mhz needs gmf_cap radar or radar_kept.");
    end
end
% Agencies whose ATC radars keep every record (two frequencies) while the
% rest keep one (Nick, December 18, 2026: two frequencies for the FAA
% radars only). The agency is the first word of the record id.
c.two_freq_agencies = strings(0, 1);
if any(strtrim(T.setting) == "two_freq_agencies") && lower(strtrim(get("two_freq_agencies"))) ~= "none"
    a = strtrim(split(get("two_freq_agencies"), ";"));
    if any(a == "" | contains(a, " "))
        error("retune:cpsatSettings", "two_freq_agencies must be agency codes separated by "";"", or none (got %s).", get("two_freq_agencies"));
    end
    c.two_freq_agencies = a(:);
end
% Per-record forbidden channels (maritime NEXRAD limits; Nick, December 19,
% 2026): channel_limits on reads the inputs sheet channel_limits;
% limits_floor_mhz is the lower edge a record falls back to when its limits
% cover its whole candidate range (decision DM10).
c.channel_limits = "off";
if any(strtrim(T.setting) == "channel_limits")
    c.channel_limits = lower(get("channel_limits"));
end
if ~ismember(c.channel_limits, ["off", "on"])
    error("retune:cpsatSettings", "channel_limits must be off or on (got %s).", c.channel_limits);
end
c.limits_floor_mhz = NaN;
if any(strtrim(T.setting) == "limits_floor_mhz")
    c.limits_floor_mhz = str2double(get("limits_floor_mhz"));
end
if c.channel_limits == "on" && ~isfinite(c.limits_floor_mhz)
    error("retune:cpsatSettings", "channel_limits on needs limits_floor_mhz (MHz).");
end
c.limits = table();
% The ATC fundamental, not only its center, inside a band, and pairs of
% radars that keep the separation they work at today.
c.atc_emission_band_mhz = [NaN NaN]; c.atc_edge_att_db = NaN; c.atc_range = table();
if any(strtrim(T.setting) == "atc_emission_band_mhz") && lower(get("atc_emission_band_mhz")) ~= "none"
    b = str2double(split(get("atc_emission_band_mhz"), "-"))';
    if numel(b) ~= 2 || any(~isfinite(b)) || b(1) >= b(2)
        error("retune:cpsatSettings", "atc_emission_band_mhz must be lo-hi in MHz, or none (got %s).", get("atc_emission_band_mhz"));
    end
    c.atc_emission_band_mhz = b;
    c.atc_edge_att_db = str2double(get("atc_edge_att_db"));
    if ~(isfinite(c.atc_edge_att_db) && c.atc_edge_att_db > 0)
        error("retune:cpsatSettings", "atc_edge_att_db must be a number above 0 dB (got %s).", get("atc_edge_att_db"));
    end
    if c.single_freq_atc && ~c.release_first
        error("retune:cpsatSettings", "atc_emission_band_mhz needs release_first true with single_freq_atc.");
    end
end
c.todays_separation_pairs = strings(0, 2);
if any(strtrim(T.setting) == "todays_separation_pairs") && lower(get("todays_separation_pairs")) ~= "none"
    s = split(get("todays_separation_pairs"), ";");
    if any(count(s, "|") ~= 1)
        error("retune:cpsatSettings", "todays_separation_pairs must be id1|id2 pairs separated by "";"", or none (got %s).", get("todays_separation_pairs"));
    end
    p = strtrim([extractBefore(s(:), "|"), extractAfter(s(:), "|")]);
    if any(p == "", "all") || any(p(:, 1) == p(:, 2)) || height(unique(sort(p, 2), "rows")) ~= height(p)
        error("retune:cpsatSettings", "todays_separation_pairs has a blank id, a record paired with itself, or a pair listed twice (%s).", get("todays_separation_pairs"));
    end
    c.todays_separation_pairs = p;
end
c.flex_goals = "off";
if any(strtrim(T.setting) == "flex_goals")
    c.flex_goals = get("flex_goals");
end
if ~ismember(c.flex_goals, ["off", "cross_agency_then_waves"])
    error("retune:cpsatSettings", "flex_goals must be off or cross_agency_then_waves (got %s).", c.flex_goals);
end
% Switch-first goal (Nick, December 22, 2026: clear the ATC near the
% largest urban areas first).
c.first_goal = "off";
if any(strtrim(T.setting) == "first_goal")
    c.first_goal = lower(strtrim(get("first_goal")));
end
if ~ismember(c.first_goal, ["off", "on"])
    error("retune:cpsatSettings", "first_goal must be off or on (got %s).", c.first_goal);
end
c.switch_waves_phase_order = false;
if any(strtrim(T.setting) == "switch_waves_phase_order")
    v = lower(get("switch_waves_phase_order"));
    if ~ismember(v, ["true", "false"])
        error("retune:cpsatSettings", "switch_waves_phase_order must be true or false (got %s).", v);
    end
    c.switch_waves_phase_order = v == "true";
end
% Fewest waves after every other goal (Nick, December 31, 2026).
c.waves_last = false;
if any(strtrim(T.setting) == "waves_last")
    v = lower(strtrim(get("waves_last")));
    if ~ismember(v, ["true", "false"])
        error("retune:cpsatSettings", "waves_last must be true or false (got %s).", v);
    end
    c.waves_last = v == "true";
end
if c.waves_last && c.switch_waves_phase_order
    error("retune:cpsatSettings", "waves_last needs switch_waves_phase_order false (mixed waves).");
end
% Baseline solver (Nick, December 17, 2026, 22:19: "let's have the
% baseline be seeded with a single. But just the baseline run and not all
% the other scenarios"): read here, applied only when the pipeline's
% baseline step 3 asks (retune_step3_cpsat_rev1 baseline=true).
c.baseline_workers = NaN; c.baseline_seed = -1;
if any(strtrim(T.setting) == "baseline_workers")
    c.baseline_workers = str2double(get("baseline_workers"));
    if ~isfinite(c.baseline_workers) || c.baseline_workers < 1 || c.baseline_workers ~= round(c.baseline_workers)
        error("retune:cpsatSettings", "baseline_workers must be a whole number at least 1 (got %s).", get("baseline_workers"));
    end
end
if any(strtrim(T.setting) == "baseline_seed")
    c.baseline_seed = str2double(get("baseline_seed"));
    if ~isfinite(c.baseline_seed) || c.baseline_seed < 0 || c.baseline_seed ~= round(c.baseline_seed)
        error("retune:cpsatSettings", "baseline_seed must be a whole number at least 0 (got %s).", get("baseline_seed"));
    end
end
% Which separation step 3 plans against (Nick, December 18, 2026: a
% scenario with the calculated separation only, at most a ceiling, with no
% GMF cap): required (default, the link budget's required separation) or
% calculated (calculated_separation_rows_rev1 on the evaluated pairs file;
% calculated_ceiling_mhz needed).
c.separation = "required"; c.calculated_ceiling_mhz = NaN;
if any(strtrim(T.setting) == "separation")
    c.separation = lower(strtrim(get("separation")));
    if ~ismember(c.separation, ["required", "calculated"])
        error("retune:cpsatSettings", "separation must be required or calculated (got %s).", get("separation"));
    end
end
if any(strtrim(T.setting) == "calculated_ceiling_mhz")
    c.calculated_ceiling_mhz = str2double(get("calculated_ceiling_mhz"));
end
if c.separation == "calculated" && ~(isfinite(c.calculated_ceiling_mhz) && c.calculated_ceiling_mhz > 0)
    error("retune:cpsatSettings", "separation calculated needs calculated_ceiling_mhz above 0.");
end
% Work-based limit for the baseline (Nick, December 18, 2026: "3", a
% deterministic limit with a larger budget, so a level stopped early still
% repeats): baseline_dtime per goal level in CP-SAT deterministic time,
% and baseline_seconds, the wall cap per level that replaces seconds.
c.baseline_dtime = 0; c.baseline_seconds = NaN;
if any(strtrim(T.setting) == "baseline_dtime")
    c.baseline_dtime = str2double(get("baseline_dtime"));
    if ~isfinite(c.baseline_dtime) || c.baseline_dtime <= 0
        error("retune:cpsatSettings", "baseline_dtime must be a number above 0 (got %s).", get("baseline_dtime"));
    end
end
if any(strtrim(T.setting) == "baseline_seconds")
    c.baseline_seconds = str2double(get("baseline_seconds"));
    if ~isfinite(c.baseline_seconds) || c.baseline_seconds <= 0
        error("retune:cpsatSettings", "baseline_seconds must be a number above 0 (got %s).", get("baseline_seconds"));
    end
end
c.margin_mhz = 0; c.margin_case = ""; c.margin_w = 1; c.margin_rank = "last";
if any(strtrim(T.setting) == "margin_mhz")
    c.margin_mhz = str2double(get("margin_mhz"));
end
if ~isfinite(c.margin_mhz) || c.margin_mhz < 0
    error("retune:cpsatSettings", "margin_mhz must be a number at least 0.");
end
% The margin settings are read at margin_mhz = 0 too: a scenario row may set
% margin_mhz above 0 and then needs this sheet's margin_case, margin_w and
% margin_rank (Nick, December 18, 2026: "Fix the bug"). margin_case is
% required only when this sheet's margin_mhz is above 0.
if c.margin_mhz > 0 || any(strtrim(T.setting) == "margin_case")
    c.margin_case = get("margin_case");
end
if any(strtrim(T.setting) == "margin_w")
    c.margin_w = str2double(get("margin_w"));
end
if ~isfinite(c.margin_w) || c.margin_w <= 0
    error("retune:cpsatSettings", "margin_w must be a number above 0.");
end
if any(strtrim(T.setting) == "margin_rank")
    c.margin_rank = get("margin_rank");
end
if ~ismember(c.margin_rank, ["last", "before_floor", "same_family_first", "pairs_first"])
    error("retune:cpsatSettings", "margin_rank must be last, before_floor, same_family_first or pairs_first (got %s).", c.margin_rank);
end
c.no_working_separation_mhz = NaN;
if any(strtrim(T.setting) == "no_working_separation_mhz")
    c.no_working_separation_mhz = str2double(get("no_working_separation_mhz"));
end
c.baseline = "standard";
if any(strtrim(T.setting) == "baseline")
    c.baseline = get("baseline");
end
if ~ismember(c.baseline, ["standard", "nexrad_clear_single_move"])
    error("retune:cpsatSettings", "baseline must be standard or nexrad_clear_single_move (got %s).", c.baseline);
end
if c.waves_last && c.baseline == "nexrad_clear_single_move" && ~ismember(get("nc_stage_b_mode"), ["phased", "any"])
    % the last solve never lets a NEXRAD wait for an ATC radar; in the other
    % modes stage B could, and its plan wouldn't fit (red team 2026-12-31 RT-02)
    error("retune:cpsatSettings", "waves_last needs nc_stage_b_mode phased or any (got %s).", get("nc_stage_b_mode"));
end
% NEXRAD on today's frequencies; only the ATC retune (Nick, December 21,
% 2026: "We keep the nexrad in their current gmf frequency and then just
% retune the atc out of 2700-2800mhz").
c.nexrad_fixed = false;
if any(strtrim(T.setting) == "nexrad_fixed")
    v = lower(strtrim(get("nexrad_fixed")));
    if ~ismember(v, ["true", "false"])
        error("retune:cpsatSettings", "nexrad_fixed must be true or false (got %s).", v);
    end
    c.nexrad_fixed = v == "true";
end
if c.nexrad_fixed && c.baseline == "nexrad_clear_single_move"
    error("retune:cpsatSettings", "nexrad_fixed needs baseline standard: nexrad_clear_single_move moves every NEXRAD.");
end
if c.baseline ~= "nexrad_clear_single_move" && (c.margin_rank == "pairs_first" || c.margin_rank == "same_family_first" && ~c.nexrad_fixed)
    error("retune:cpsatSettings", "margin_rank %s needs baseline nexrad_clear_single_move (got %s); same_family_first also takes nexrad_fixed true.", ...
        c.margin_rank, c.baseline);
end
% The switch-first level sees only the one standard solve and mixed waves:
% with stage B's margin rows or step-ordered waves, a credited radar could
% switch after wave 1 (red team 2026-12-22 RT-01, RT-02).
if c.first_goal == "on" && c.baseline ~= "standard"
    error("retune:cpsatSettings", "first_goal needs baseline standard (got %s).", c.baseline);
end
if c.first_goal == "on" && c.switch_waves_phase_order
    error("retune:cpsatSettings", "first_goal needs switch_waves_phase_order false (mixed waves).");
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
