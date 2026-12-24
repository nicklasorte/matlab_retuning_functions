function T = link_budget_pair_rows_rev1(app, gmf, ev, gain, otr, sys, opts)
%link_budget_pair_rows_rev1  Every link budget term and separation of the pairs above a screening I/N.
%
%   T = link_budget_pair_rows_rev1(app, gmf, ev, gain, otr, sys,
%   screen_in_db=..., ceiling_mhz=..., cap_from_mhz=..., margin_mhz=...)
%   keeps the directed record pairs whose I/N on one channel is above
%   screen_in_db and returns one row per pair, highest I/N first.
%
%   gmf   step 1 table: gmf_serial, site_id, radar_type, location_key
%         (records with the same three are one radar), gmf_freq_mhz
%   ev    evaluated pairs: tx_serial, rx_serial, tx_type, rx_type,
%         delta_f_calculated_mhz (NaN: no separation works),
%         delta_f_current_mhz, in_db, i_n_no_fdr_db (NaN: colocated or
%         outside the screen; left out), fdr_current_db, i_n_current_db
%   gain  tx_serial, rx_serial, distance_km, pathloss_db, mag_dbi, pct,
%         and optionally mac_method
%   otr   tx_type, rx_type, otr_db (fdr_type_pairs_rev1)
%   sys   radar_type, tx_peak_power_dbm, tx_loss_db, tx_mainbeam_gain_dbi,
%         rx_bandwidth_mhz, rx_noise_figure_db, rx_noise_dbm, rx_loss_db,
%         rx_mainbeam_gain_dbi
%
%   Options:
%     screen_in_db  a pair at or below this I/N on one channel is left out
%     ceiling_mhz   largest separation; a pair with none that works gets it
%     cap_from_mhz  a pair whose separation is at least this many MHz takes
%                   today's smallest separation between any records of the
%                   two radars when that is smaller (cpsat_problem_rev1;
%                   Inf: no cap)
%     margin_mhz    separation of a margin pair: neither direction needs a
%                   separation and either direction is above screen_in_db
%                   (cpsat_margin_rows_rev1)
%
%   T  tx_serial, rx_serial, tx_type, rx_type, distance_km,
%      tx_peak_power_dbm, tx_loss_db, mag_dbi, gain_basis, pathloss_db,
%      rx_loss_db, otr_db, interference_dbm, rx_bandwidth_mhz,
%      rx_noise_figure_db, rx_noise_dbm, i_n_on_tune_db, current_mhz,
%      fdr_current_db, i_n_current_db, calculated_mhz, ceiling_mhz,
%      hybrid_mhz, set_by, pair_hybrid_mhz (larger of the two directions),
%      margin (logical), with_margin_mhz
%
%   Errors: retune:workbook (missing column or value; terms that don't
%   rebuild the evaluated I/N; a link budget screen too tight for
%   screen_in_db: it used main beam to main beam gain at in_db, so a pair
%   it left out can reach in_db plus the mutual gain minus both main
%   beams).
%
%   Built-ins: ismember, findgroups, accumarray, splitapply, sortrows.
arguments
    app %#ok<INUSA> headless-first signature
    gmf table
    ev table
    gain table
    otr table
    sys table
    opts.screen_in_db (1, 1) double {mustBeFinite}
    opts.ceiling_mhz (1, 1) double {mustBePositive, mustBeFinite}
    opts.cap_from_mhz (1, 1) double {mustBeNonnegative}
    opts.margin_mhz (1, 1) double {mustBeNonnegative, mustBeFinite}
end
need(gmf, ["gmf_serial", "site_id", "radar_type", "location_key", "gmf_freq_mhz"], "gmf");
need(ev, ["tx_serial", "rx_serial", "tx_type", "rx_type", "delta_f_calculated_mhz", "delta_f_current_mhz", "in_db", ...
    "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"], "evaluated pairs");
need(gain, ["tx_serial", "rx_serial", "distance_km", "pathloss_db", "mag_dbi", "pct"], "gain table");
ev = ev(~isnan(ev.i_n_no_fdr_db), :);

rej = lookup(otr, ["tx_type", "rx_type"], ev(:, ["tx_type", "rx_type"]), "otr_db", "on-tune rejection");
in = ev.i_n_no_fdr_db - rej;
g = lookup(gain, ["tx_serial", "rx_serial"], ev(:, ["tx_serial", "rx_serial"]), ["distance_km", "pathloss_db", "mag_dbi", "pct"], "path loss and gain");
tx = lookup(sys, "radar_type", renamevars(ev(:, "tx_type"), "tx_type", "radar_type"), ["tx_peak_power_dbm", "tx_loss_db", "tx_mainbeam_gain_dbi"], "transmitter values");
rx = lookup(sys, "radar_type", renamevars(ev(:, "rx_type"), "rx_type", "radar_type"), ...
    ["rx_loss_db", "rx_bandwidth_mhz", "rx_noise_figure_db", "rx_noise_dbm", "rx_mainbeam_gain_dbi"], "receiver values");
i_dbm = tx(:, 1) - tx(:, 2) + g(:, 3) - g(:, 2) - rx(:, 1) - rej;
if any(abs(i_dbm - rx(:, 4) - in) > 1e-6)
    error("retune:workbook", "%d pairs: the link budget terms don't rebuild the evaluated I/N.", nnz(abs(i_dbm - rx(:, 4) - in) > 1e-6));
end
reach = max(ev.in_db + g(:, 3) - tx(:, 3) - rx(:, 5));
if reach > opts.screen_in_db
    error("retune:workbook", "The link budget's screen can leave out pairs up to %.1f dB I/N, above the %g dB asked for. Run a link budget case at %g dB.", ...
        reach, opts.screen_in_db, opts.screen_in_db);
end

gb = compose("%g%%", g(:, 4));
if ismember("mac_method", string(gain.Properties.VariableNames))
    [~, k] = ismember(ev(:, ["tx_serial", "rx_serial"]), gain(:, ["tx_serial", "rx_serial"]), "rows");
    gb(startsWith(string(gain.mac_method(k)), "synchronized")) = "Synchronized, worst case";
end

calc = ev.delta_f_calculated_mhz;
ceil_mhz = min(calc, opts.ceiling_mhz);     % min leaves the ceiling where calc is NaN
hyb = ceil_mhz;
at = ceil_mhz >= opts.ceiling_mhz;
% Today's smallest separation between the two radars, for the capped rows.
radar = findgroups(gmf.site_id, string(gmf.radar_type), string(gmf.location_key));
f = splitapply(@(v) {v}, gmf.gmf_freq_mhz, radar);
[a_ok, a] = ismember(ev.tx_serial, string(gmf.gmf_serial));
[b_ok, b] = ismember(ev.rx_serial, string(gmf.gmf_serial));
if ~all(a_ok & b_ok)
    error("retune:workbook", "%d evaluated pairs name a record that isn't in the step 1 table.", nnz(~(a_ok & b_ok)));
end
ra = radar(a); rb = radar(b);
if any(ra == rb)
    error("retune:workbook", "%d evaluated pairs are inside one radar but have an I/N.", nnz(ra == rb));
end
r = find(ceil_mhz >= opts.cap_from_mhz)';
capped = false(height(ev), 1);
for q = r       % a few hundred rows; built-ins considered: pdist2 needs equal record counts per radar
    d = min(abs(f{ra(q)} - f{rb(q)}'), [], "all");
    if d < hyb(q)
        hyb(q) = d;
        capped(q) = true;
    end
end
set_by = repmat("Calculated", height(ev), 1);
set_by(hyb == 0) = "None needed";
set_by(at) = "Ceiling";
set_by(capped) = "Today's separation";

% The larger direction of each record pair, over every evaluated pair.
[~, ~, p] = unique([min(a, b), max(a, b)], "rows");
pair_hyb = accumarray(p, hyb, [], @max);
pair_hyb = pair_hyb(p);
margin = pair_hyb == 0;
with_margin = pair_hyb;
with_margin(margin) = opts.margin_mhz;

T = table(ev.tx_serial, ev.rx_serial, ev.tx_type, ev.rx_type, g(:, 1), tx(:, 1), tx(:, 2), g(:, 3), gb, g(:, 2), rx(:, 1), rej, i_dbm, ...
    rx(:, 2), rx(:, 3), rx(:, 4), in, ev.delta_f_current_mhz, ev.fdr_current_db, ev.i_n_current_db, calc, ceil_mhz, hyb, set_by, pair_hyb, margin, with_margin, ...
    VariableNames=["tx_serial", "rx_serial", "tx_type", "rx_type", "distance_km", "tx_peak_power_dbm", "tx_loss_db", "mag_dbi", "gain_basis", "pathloss_db", ...
    "rx_loss_db", "otr_db", "interference_dbm", "rx_bandwidth_mhz", "rx_noise_figure_db", "rx_noise_dbm", "i_n_on_tune_db", "current_mhz", "fdr_current_db", ...
    "i_n_current_db", "calculated_mhz", "ceiling_mhz", "hybrid_mhz", "set_by", "pair_hybrid_mhz", "margin", "with_margin_mhz"]);
T = sortrows(T(in > opts.screen_in_db, :), "i_n_on_tune_db", "descend");
end

function v = lookup(S, keys, K, cols, what)
% Values of cols for each row of K; every row must have exactly one match.
need(S, [keys, cols], what);
kt = S(:, keys);
if height(unique(kt)) ~= height(kt)
    error("retune:workbook", "The %s table lists a key twice.", what);
end
[ok, i] = ismember(K, kt, "rows");
if ~all(ok)
    error("retune:workbook", "%d pairs have no %s.", nnz(~ok), what);
end
v = S{i, cols};
if any(~isfinite(v), "all")
    error("retune:workbook", "%d pairs have a blank %s value.", nnz(any(~isfinite(v), 2)), what);
end
end

function need(T, cols, what)
miss = setdiff(cols, string(T.Properties.VariableNames), "stable");
if ~isempty(miss)
    error("retune:workbook", "%s needs columns %s.", what, strjoin(miss, ", "));
end
end
