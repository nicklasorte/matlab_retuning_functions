function [T, R, S] = plan_interference_check_rev1(app, plan, gmf, ev, curves, opts)
%plan_interference_check_rev1  Single-entry I/N of a finished plan at its new frequencies, against the criterion and today.
%
%   [T, R, S] = plan_interference_check_rev1(app, plan, gmf, ev, curves)
%   computes, for every ordered pair of radars on the air in the plan, the
%   I/N at the planned frequencies: the link budget's I/N before frequency
%   dependent rejection (FDR) minus the FDR at the planned separation. The
%   plan's own check compares separations with the separations the solver
%   was given, which a ceiling or a cap at today's separation may have
%   lowered; this check goes back to the I/N criterion.
%
%   plan    table: radar_id (record serial), new_freq_mhz, and optionally
%           released (1: the record is off the air and is left out)
%   gmf     step 1 table: gmf_serial, site_id, radar_type, location_key
%           (records with the same three are one radar), family, gmf_freq_mhz
%           (today's frequency), lat_deg, lon_deg
%   ev      the link budget's evaluated pairs: tx_serial, rx_serial,
%           tx_type, rx_type, delta_f_calculated_mhz, delta_f_current_mhz,
%           in_db, i_n_no_fdr_db, fdr_current_db, i_n_current_db. A pair
%           with no i_n_no_fdr_db (colocated, or outside the smooth-earth
%           limit) isn't checked.
%   curves  FDR curves (fdr_type_pairs_rev1): tx_type, rx_type,
%           delta_f_mhz, fdr_db. Linear between grid points; past the last
%           point the last value holds.
%
%   Name-value options:
%     edges       the separations the plan was solved with (tx, rx,
%                 required_mhz, radar_capped); empty: used_mhz is NaN
%     same_db     I/N changes up to this size count as the same (0.05 dB)
%     fdr_tol_db  largest difference allowed between curves and the
%                 evaluated pairs' fdr_current_db (0.01 dB)
%
%   Two-frequency radars: each ordered radar pair counts once, at its worst
%   record pair. "Today" is the worst I/N over every record pair of the two
%   radars at today's frequencies, records the plan releases included.
%
%   T  one row per ordered radar pair above the criterion, worst first:
%      tx_serial, rx_serial, tx_type, rx_type, distance_km, in_db,
%      i_n_plan_db, excess_db, i_n_today_db, change_db, against_today
%      (better, same, worse), planned_mhz, used_mhz, calculated_mhz (NaN:
%      no separation works), today_min_mhz, and cause:
%        below_used           the plan is closer than the separation it was
%                             given (the plan itself fails)
%        both_stay            the same, but both records keep today's
%                             frequencies (the solver passes such a pair)
%        no_separation_works  no separation in the link budget's search
%                             meets the criterion
%        todays_separation    the pair was given today's separation
%        ceiling              the pair was given a lower ceiling
%        capped               lowered, with no edges to say how
%   R  one row per receiving radar on the air: rx_serial, radar_type,
%      family, n_checked, n_above, worst_i_n_db, worst_excess_db,
%      worst_tx_serial, worst_i_n_today_db, n_above_today, n_above_worse
%   S  struct: n_radars, n_pairs_checked, n_above, n_radars_above, in_db
%      (the criteria, unique), max_i_n_db, max_excess_db,
%      median_excess_db, n_better, n_same, n_worse, n_above_today,
%      n_radars_above_today, n_no_separation_works, n_todays_separation,
%      n_ceiling, n_capped, n_both_stay, n_below_used
%
%   Every I/N is single-entry, on the link budget's own power basis.
%
%   Errors: retune:planInterference (missing column, a plan record not in
%   gmf, a frequency or FDR curve missing, or curves that don't reproduce
%   the evaluated pairs' FDR).
%
%   Built-ins: findgroups, accumarray, interp1, ismember, sortrows, and
%   distance with wgs84Ellipsoid (Mapping Toolbox).
arguments
    app %#ok<INUSA> headless-first signature
    plan table
    gmf table
    ev table
    curves table
    opts.edges table = table()
    opts.same_db (1, 1) double {mustBeNonnegative} = 0.05
    opts.fdr_tol_db (1, 1) double {mustBePositive} = 0.01
end
need(plan, ["radar_id", "new_freq_mhz"], "plan");
need(gmf, ["gmf_serial", "site_id", "radar_type", "location_key", "family", "gmf_freq_mhz", "lat_deg", "lon_deg"], "gmf");
need(ev, ["tx_serial", "rx_serial", "tx_type", "rx_type", "delta_f_calculated_mhz", "delta_f_current_mhz", "in_db", ...
    "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"], "evaluated pairs");
need(curves, ["tx_type", "rx_type", "delta_f_mhz", "fdr_db"], "FDR curves");

ser = string(gmf.gmf_serial);
radar = findgroups(gmf.site_id, string(gmf.radar_type), string(gmf.location_key));
[in_gmf, kp] = ismember(string(plan.radar_id), ser);
if ~all(in_gmf)
    error("retune:planInterference", "%d plan records aren't in the step 1 table.", nnz(~in_gmf));
end
on = true(height(plan), 1);
if ismember("released", string(plan.Properties.VariableNames))
    on = double(plan.released) ~= 1;
end
if any(~isfinite(plan.new_freq_mhz(on)))
    error("retune:planInterference", "%d plan records on the air have no frequency.", nnz(~isfinite(plan.new_freq_mhz(on))));
end
fin = NaN(numel(ser), 1);                % final frequency per step 1 record; NaN: off the air
fin(kp(on)) = plan.new_freq_mhz(on);
air = false(max(radar), 1);
air(radar(kp(on))) = true;               % radars on the air

[a, it] = ismember(string(ev.tx_serial), ser);
[b, ir] = ismember(string(ev.rx_serial), ser);
q = a & b & isfinite(ev.i_n_no_fdr_db);
ev = ev(q, :); it = it(q); ir = ir(q);
q = radar(it) ~= radar(ir) & air(radar(it)) & air(radar(ir));
ev = ev(q, :); it = it(q); ir = ir(q);
n = height(ev);

% FDR at the planned separation, one interpolation per type pair.
planned = abs(fin(it) - fin(ir));        % NaN when either record is off the air
key = string(ev.tx_type) + "|" + string(ev.rx_type);
ckey = string(curves.tx_type) + "|" + string(curves.rx_type);
[g, names] = findgroups(key);
fdr = NaN(n, 1);
worst_fit = 0;
for k = 1:numel(names)
    c = curves(ckey == names(k), :);
    if height(c) < 2
        error("retune:planInterference", "No FDR curve for %s.", names(k));
    end
    r = g == k;
    top = max(c.delta_f_mhz);
    fdr(r) = interp1(c.delta_f_mhz, c.fdr_db, min(planned(r), top, "includenan"));
    % The curves must give back the FDR the link budget used today.
    [ong, m] = ismember(ev.delta_f_current_mhz(r), c.delta_f_mhz);
    was = ev.fdr_current_db(r);
    dif = abs(c.fdr_db(m(ong)) - was(ong));
    worst_fit = max([worst_fit; dif(isfinite(dif))]);
end
if worst_fit > opts.fdr_tol_db
    error("retune:planInterference", "The FDR curves differ from the evaluated pairs by up to %.3g dB: they come from other inputs.", worst_fit);
end
i_n = ev.i_n_no_fdr_db - fdr;
excess = i_n - ev.in_db;

% One group per ordered radar pair.
[p, tr, rr] = findgroups(radar(it), radar(ir));
np = numel(tr);
today = accumarray(p, ev.i_n_current_db, [np 1], @max, NaN);
today_ex = accumarray(p, ev.i_n_current_db - ev.in_db, [np 1], @max, NaN);
today_min = accumarray(p, ev.delta_f_current_mhz, [np 1], @min, NaN);
v = find(isfinite(excess));
[~, o] = sortrows([p(v), -excess(v)]);
v = v(o);
[pw, first] = unique(p(v), "stable");
w = v(first);                             % worst record pair of each radar pair on the air
tol = 1e-9;                               % at the criterion passes, as in the link budget
is_above = excess(w) > tol;

x = w(is_above); px = pw(is_above);
change = i_n(x) - today(px);
against = repmat("same", numel(x), 1);
against(change < -opts.same_db) = "better";
against(change > opts.same_db) = "worse";
calc = ev.delta_f_calculated_mhz(x);
used = NaN(numel(x), 1);
rcap = false(numel(x), 1);
have = ~isempty(opts.edges);
if have
    need(opts.edges, ["tx", "rx", "required_mhz"], "edges");
    [he, ke] = ismember(string(ev.tx_serial(x)) + "|" + string(ev.rx_serial(x)), string(opts.edges.tx) + "|" + string(opts.edges.rx));
    used = zeros(numel(x), 1);            % no edge: the solver was asked for 0 MHz
    used(he) = opts.edges.required_mhz(ke(he));
    if ismember("radar_capped", string(opts.edges.Properties.VariableNames))
        rcap(he) = double(opts.edges.radar_capped(ke(he))) == 1;
    end
end
cause = repmat("ceiling", numel(x), 1);
if ~have, cause(:) = "capped"; end
cause(rcap | (have & abs(used - ev.delta_f_current_mhz(x)) < tol)) = "todays_separation";
cause(~isfinite(calc)) = "no_separation_works";
cause(have & planned(x) < used - tol) = "below_used";
cause(~have & planned(x) >= calc - tol) = "below_used";
stay = fin == gmf.gmf_freq_mhz;
cause(cause == "below_used" & stay(it(x)) & stay(ir(x))) = "both_stay";
dist = distance(gmf.lat_deg(it(x)), gmf.lon_deg(it(x)), gmf.lat_deg(ir(x)), gmf.lon_deg(ir(x)), wgs84Ellipsoid("kilometer"));
T = table(string(ev.tx_serial(x)), string(ev.rx_serial(x)), string(ev.tx_type(x)), string(ev.rx_type(x)), dist(:), ev.in_db(x), ...
    i_n(x), excess(x), today(px), change, against, planned(x), used, calc, today_min(px), cause, ...
    VariableNames=["tx_serial", "rx_serial", "tx_type", "rx_type", "distance_km", "in_db", "i_n_plan_db", "excess_db", ...
    "i_n_today_db", "change_db", "against_today", "planned_mhz", "used_mhz", "calculated_mhz", "today_min_mhz", "cause"]);
T = sortrows(T, "excess_db", "descend");

% One row per receiving radar on the air.
ra = find(air);
nr = numel(ra);
row = zeros(numel(air), 1); row(ra) = 1:nr;
kon = kp(on);
[~, f1] = unique(radar(kon), "first");    % sorted by radar, as ra is
rec = kon(f1);
vic = row(rr(pw));
R = table(ser(rec), string(gmf.radar_type(rec)), string(gmf.family(rec)), VariableNames=["rx_serial", "radar_type", "family"]);
R.n_checked = accumarray(vic, 1, [nr 1]);
R.n_above = accumarray(vic(is_above), 1, [nr 1]);
R.worst_i_n_db = NaN(nr, 1); R.worst_excess_db = NaN(nr, 1); R.worst_tx_serial = strings(nr, 1);
[~, o] = sortrows([vic, -excess(w)]);
[vu, first] = unique(vic(o), "stable");
b1 = w(o(first));
R.worst_i_n_db(vu) = i_n(b1); R.worst_excess_db(vu) = excess(b1); R.worst_tx_serial(vu) = string(ev.tx_serial(b1));
R.worst_i_n_today_db = accumarray(row(rr), today, [nr 1], @max, NaN);
R.n_above_today = accumarray(row(rr), double(today_ex > tol), [nr 1]);
R.n_above_worse = accumarray(row(rr(px)), double(against == "worse"), [nr 1]);

S = struct(n_radars=nr, n_pairs_checked=numel(w), n_above=numel(x), n_radars_above=nnz(R.n_above > 0), ...
    in_db=unique(ev.in_db(w))', max_i_n_db=max([i_n(x); NaN]), max_excess_db=max([excess(x); NaN]), ...
    median_excess_db=median(excess(x)), n_better=nnz(against == "better"), n_same=nnz(against == "same"), ...
    n_worse=nnz(against == "worse"), n_above_today=nnz(today_ex > tol), n_radars_above_today=nnz(R.n_above_today > 0), ...
    n_no_separation_works=nnz(cause == "no_separation_works"), n_todays_separation=nnz(cause == "todays_separation"), ...
    n_ceiling=nnz(cause == "ceiling"), n_capped=nnz(cause == "capped"), ...
    n_both_stay=nnz(cause == "both_stay"), n_below_used=nnz(cause == "below_used"));
end

function need(T, cols, what)
% Stop when a table lacks a column.
miss = setdiff(cols, string(T.Properties.VariableNames), "stable");
if ~isempty(miss)
    error("retune:planInterference", "The %s table needs columns %s.", what, strjoin(miss, ", "));
end
end
