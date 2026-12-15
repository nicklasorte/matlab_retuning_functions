function [radars, edges, info] = load_ga_phase_inputs_rev1(app, gmf, lb, settings, phase, opts)
%load_ga_phase_inputs_rev1  GA radar and edge tables for one phase, from the GMF table and link budget.
%
%   [radars, edges, info] = load_ga_phase_inputs_rev1(app, gmf, lb, settings, phase)
%
%   gmf       clean GMF records in scope (step 1 output, already filtered,
%             for example to a few states): gmf_serial, family,
%             radar_type, site_id, location_key, gmf_freq_mhz
%   lb        link budget rows (step 2 CSV): tx_gmf_serial, rx_gmf_serial,
%             delta_f_required_mhz (no row means 0 MHz)
%   settings  read_ga_settings_rev1 output (the GA settings sheet)
%   phase     a phase name with <name>_move_family, <name>_from_lo_mhz,
%             <name>_from_hi_mhz, <name>_to_lo_mhz, <name>_to_hi_mhz, and
%             optionally <name>_after rows in the settings. 1 and 2 mean
%             "phase1" and "phase2"
%
%   Name-value option: current_override, a table (gmf_serial, freq_mhz)
%   of new current frequencies, for example an earlier phase's plan.
%
%   For the phase's family, a record moves when its current frequency is
%   at or above <name>_from_lo_mhz and below <name>_from_hi_mhz. With
%   move_whole_radar true, the other record of
%   the same radar moves too. Records of one radar share a radar_group:
%   same site_id, radar_type, and location_key (the step 2 colocated
%   rule). They switch together, so they are exempt from the any-order
%   check between them. Movers get candidates to_lo:raster:to_hi
%   (inclusive), listed in <name>_search_order: high_first (to_hi down to
%   to_lo) or low_first. The exact search tries them in that order, so
%   high_first starts each mover at the top of its band (Nick, December 15,
%   2026: start the ATC at 2900 MHz and work down). Everything else is
%   fixed at its current frequency.
%
%   Optional movers (Nick, December 15, 2026: pull NEXRAD and ATC out of
%   2800-2810 MHz only if the others still find a home out of 2700-2800
%   MHz): a record of the family at or above <name>_from_hi_mhz and below
%   <name>_optional_from_hi_mhz moves too, flagged optional (with
%   move_whole_radar, a radar is optional when none of its records is a
%   core mover). The staged search keeps an optional mover in place before
%   a core one (prefer_optional_rev1). Channels below <name>_avoid_below_mhz
%   go to the end of every mover's list, so they are used last. Set
%   optional_from_hi_mhz = from_hi_mhz and avoid_below_mhz = to_lo_mhz for
%   neither.
%
%   radars: radar_id (gmf_serial), moving, current_freq_mhz,
%   candidates_mhz, radar_group, family, radar_type. edges: tx, rx
%   (gmf_serial), required_mhz. info: n_records, n_moving, n_split_radars
%   (moving radars with a record on each side of from_hi), n_edges,
%   ga_settings (struct of the GA settings, with
%   freq_hole_set = [from_lo from_hi]), max_generations (watchdog limit),
%   phase (name), after (the phase whose plan must be in place first, from
%   <name>_after; "" if none).
%
%   Errors: retune:gaLoader (unknown phase, gmf_serial not unique, a link
%   budget serial not in gmf, a NaN, infinite, or negative separation,
%   which includes an unsolvable pair the link budget didn't cap, a
%   directed pair listed twice, an override serial not in gmf, a missing
%   setting).
%
%   Built-ins: findgroups, ismember, unique with "rows", splitapply.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    gmf table
    lb table
    settings table
    phase (1, 1)
    opts.current_override table = table(strings(0, 1), zeros(0, 1), VariableNames=["gmf_serial", "freq_mhz"])
end

if isnumeric(phase)
    phase = "phase" + phase;
end
phase = string(phase);
if ~any(string(settings.setting) == phase + "_move_family")
    error("retune:gaLoader", "Unknown phase %s: no %s_move_family setting.", phase, phase);
end
get = @(name) setting_value(settings, name);
p = phase + "_";
after = "";
if any(string(settings.setting) == p + "after")
    after = get(p + "after");
end
family = get(p + "move_family");
from_lo = str2double(get(p + "from_lo_mhz"));
from_hi = str2double(get(p + "from_hi_mhz"));
to_lo = str2double(get(p + "to_lo_mhz"));
to_hi = str2double(get(p + "to_hi_mhz"));
order = get(p + "search_order");
opt_hi = str2double(get(p + "optional_from_hi_mhz"));
avoid_below = str2double(get(p + "avoid_below_mhz"));
if ~(opt_hi >= from_hi)
    error("retune:gaLoader", "%soptional_from_hi_mhz (%g) must be at least %sfrom_hi_mhz (%g).", p, opt_hi, p, from_hi);
end
if ~isfinite(avoid_below)
    error("retune:gaLoader", "%savoid_below_mhz must be a number.", p);
end
if ~ismember(order, ["high_first", "low_first"])
    error("retune:gaLoader", "%ssearch_order must be high_first or low_first, not %s.", p, order);
end
raster = str2double(get("raster_mhz"));
whole = lower(get("move_whole_radar")) == "true";

serial = string(gmf.gmf_serial);
if numel(unique(serial)) ~= numel(serial)
    error("retune:gaLoader", "gmf_serial values must be unique.");
end
cur = gmf.gmf_freq_mhz;
ov = opts.current_override;
if height(ov) > 0
    [hit, loc] = ismember(string(ov.gmf_serial), serial);
    if ~all(hit)
        error("retune:gaLoader", "current_override names serials not in gmf: %s.", strjoin(string(ov.gmf_serial(~hit)), ", "));
    end
    cur(loc) = ov.freq_mhz;
end

grp = findgroups(gmf.site_id, string(gmf.radar_type), string(gmf.location_key));
in_family = string(gmf.family) == family;
rec_core = in_family & cur >= from_lo & cur < from_hi;
rec_opt = in_family & cur >= from_hi & cur < opt_hi;      % optional movers: move only if they can
rec_moves = rec_core | rec_opt;
moving = rec_moves;
optional = rec_opt & ~rec_core;
if whole
    grp_moves = splitapply(@any, rec_moves, grp);
    grp_core = splitapply(@any, rec_core, grp);
    moving = in_family & grp_moves(grp);
    optional = moving & ~grp_core(grp);
end
grp_has_low = splitapply(@(f) any(f < from_hi), cur, grp);
grp_has_high = splitapply(@(f) any(f >= from_hi), cur, grp);
mov_grp = unique(grp(moving));
n_split = sum(grp_has_low(mov_grp) & grp_has_high(mov_grp));

n = height(gmf);
cand = num2cell(cur);
band = (to_lo:raster:to_hi)';
if order == "high_first"
    band = flip(band);        % the exact search takes candidates in list order: top of the band first
end
band = [band(band >= avoid_below); band(band < avoid_below)];   % avoided channels last, in the same order
cand(moving) = {band};
radars = table(serial, moving, cur, cand, grp, string(gmf.family), string(gmf.radar_type), optional, ...
    VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group", "family", "radar_type", "optional"]);

tx = string(lb.tx_gmf_serial);
rx = string(lb.rx_gmf_serial);
req = lb.delta_f_required_mhz;
known = ismember(tx, serial) & ismember(rx, serial);
if ~all(known)
    error("retune:gaLoader", "%d link budget rows name a serial that isn't in the GMF table (first: %s -> %s).", ...
        sum(~known), tx(find(~known, 1)), rx(find(~known, 1)));
end
bad = ~isfinite(req) | req < 0;
if any(bad)
    error("retune:gaLoader", "%d link budget rows have a NaN, infinite, or negative required separation (an unsolvable pair not capped?). First: %s -> %s.", ...
        sum(bad), tx(find(bad, 1)), rx(find(bad, 1)));
end
[~, ia] = unique([tx, rx], "rows");
if numel(ia) ~= numel(tx)
    error("retune:gaLoader", "%d directed pairs appear more than once in the link budget.", numel(tx) - numel(ia));
end
edges = table(tx, rx, req, VariableNames=["tx", "rx", "required_mhz"]);

ga = struct(pop_size=str2double(get("pop_size")), max_pop_size=str2double(get("max_pop_size")), ...
    max_iter=str2double(get("max_iter")), max_num_no_change=str2double(get("max_num_no_change")), ...
    freq_hole_set=[from_lo from_hi]);
info = struct(n_records=n, n_moving=sum(moving), n_split_radars=n_split, n_edges=height(edges), ...
    ga_settings=ga, max_generations=str2double(get("max_generations_factor")) * ga.max_iter, phase=phase, after=after);
end

function v = setting_value(settings, name)
k = find(string(settings.setting) == name, 1);
if isempty(k)
    error("retune:gaLoader", "Setting %s is missing from the GA settings.", name);
end
v = string(settings.value(k));
end
