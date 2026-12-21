function [T, P] = separation_by_distance_rev1(app, pairs, records_csv, opts)
%SEPARATION_BY_DISTANCE_REV1 Link budget separation against distance, by distance bin.
%   [T, P] = SEPARATION_BY_DISTANCE_REV1(app, pairs, records_csv,
%   Name=Value) takes the link budget's evaluated pairs (a file path, .csv
%   or .csv.gz, or the table sep_distance_read_pairs_rev1 returns: one row
%   per directed record pair the link budget checked, zeros included) and
%   the step 1 records (gmf_serial, family, lat_deg, lon_deg), keeps the
%   pairs from one transmitter family to one receiver family, adds each
%   pair's distance, and summarizes the separation in distance bins.
%   Pairs are record pairs, as the link budget evaluates them; rows of
%   category colocated (two records of one radar, no path) are left out
%   unless keep_colocated.
%
%   Separation: the column opts.column (delta_f_calculated_mhz, the link
%   budget's own answer, before any cap from today's frequencies). A pair
%   with basis icm_unsolvable (no separation protects it; no value) counts
%   at unsolvable_mhz. Every value above ceiling_mhz counts at ceiling_mhz.
%   Any other missing value stops the run.
%
%   Margin (optional): with margin_eval (a stricter link budget's evaluated
%   pairs: a file or a sep_distance_read_pairs_rev1 table) and margin_mhz
%   above 0, a record pair whose calculated separation is 0 MHz in both
%   directions here, but where the stricter list has one direction above
%   0 MHz or unsolvable, counts at margin_mhz in both directions: the
%   step 3 margin pairs (cpsat_margin_rows_rev1), judged on the calculated
%   separation alone. The pairs carry the flag margin in P; T counts them
%   in n_margin.
%
%   T, one row per bin [bin_lo_km, bin_hi_km): a pair exactly on an edge
%   goes to the upper bin, except that the last bin also includes its upper
%   edge (discretize); with an Inf last edge that is moot:
%     n_pairs, n_need       pairs, and pairs above 0 MHz
%     n_unsolvable          unsolvable pairs (counted at unsolvable_mhz)
%     n_margin              margin pairs (counted at margin_mhz)
%     share_need_pct        n_need / n_pairs * 100 (0 for an empty bin)
%     p_all_mhz             opts.pct percentile over every pair (NaN: empty)
%     p_need_mhz            the same over the pairs above 0 MHz (NaN: none)
%     max_mhz               largest separation (NaN: empty)
%     n_above_rule          pairs above rule_mhz (0 when pct is 100); a
%                           percentile below 100 is a summary, not a
%                           protection rule (red team 2026-12-21 RT-01)
%     rule_mhz              p_all_mhz made never to rise with distance:
%                           from the far end each bin takes the larger of
%                           its own value and every farther bin's; an empty
%                           bin takes the farther bins' value (0 when every
%                           farther bin is empty too)
%   T.Properties.UserData: pct, column, families, ceiling and unsolvable
%   separations, edges.
%   P, one row per kept pair: pair_id, tx_serial, rx_serial, distance_km,
%   sep_mhz, unsolvable, margin, bin.
%
%   Name-value options (no study defaults; the caller sets them):
%     tx_family, rx_family  families to keep (the records' family column)
%     edges_km              rising bin edges, first edge 0 (use Inf last to
%                           take every distance)
%     pct                   percentile, 0 to 100
%     ceiling_mhz           cap (Inf: none)
%     unsolvable_mhz        separation for an unsolvable pair, finite
%     column                separation column ("delta_f_calculated_mhz")
%     keep_colocated        keep category colocated rows (false)
%     margin_eval, margin_mhz  the margin (none: "" and 0)
%     record_ids            keep only pairs whose two records are listed
%                           (for example the records a plan keeps; empty:
%                           every record). Pairs are record pairs, so a
%                           two-record radar counts once per record pair
%                           (red team 2026-12-21 RT-03).
%
%   Distance: geodesic on the WGS84 ellipsoid (distance with
%   wgs84Ellipsoid("km")). Percentile: prctile's method, vectorized over
%   bins (group_prctile_rev1).
%   Errors (retune:): badEdges, noPairs, missingRecord, duplicateRecord,
%   nanSeparation, outsideBins, missingColumn.
%   Built-ins: ismember, distance, discretize, accumarray, cummax, prctile
%   (through group_prctile_rev1). app: [] for headless runs.
arguments
    app
    pairs
    records_csv (1, 1) string {mustBeFile}
    opts.tx_family (1, 1) string
    opts.rx_family (1, 1) string
    opts.edges_km (1, :) double {mustBeNonnegative}
    opts.pct (1, 1) double {mustBeInRange(opts.pct, 0, 100)}
    opts.ceiling_mhz (1, 1) double {mustBePositive}
    opts.unsolvable_mhz (1, 1) double {mustBePositive, mustBeFinite}
    opts.column (1, 1) string = "delta_f_calculated_mhz"
    opts.keep_colocated (1, 1) logical = false
    opts.margin_eval = ""
    opts.margin_mhz (1, 1) double {mustBeNonnegative, mustBeFinite} = 0
    opts.record_ids (:, 1) string = strings(0, 1)
end
edges = opts.edges_km;
if numel(edges) < 2 || any(diff(edges) <= 0) || edges(1) ~= 0 || any(isnan(edges))
    error("retune:badEdges", "edges_km must start at 0, rise, and have at least two values.");
end
if istable(pairs)
    E = pairs;
    if ~ismember(opts.column, string(E.Properties.VariableNames))
        error("retune:missingColumn", "the pairs table lacks column %s.", opts.column);
    end
    src = "pairs table";
else
    E = sep_distance_read_pairs_rev1(string(pairs), opts.column);
    src = string(pairs);
end

% Records: serials as text (a serial made only of digits keeps its zeros).
o = detectImportOptions(records_csv, Delimiter=",");
need = ["gmf_serial", "family", "lat_deg", "lon_deg"];
if ~all(ismember(need, string(o.VariableNames)))
    error("retune:missingColumn", "%s needs columns %s.", records_csv, strjoin(need, ", "));
end
o.SelectedVariableNames = cellstr(need);
o = setvartype(o, {'gmf_serial', 'family'}, "string");
R = readtable(records_csv, o);
[u, ~, j] = unique(R.gmf_serial);
if numel(u) < height(R)
    dup = u(find(accumarray(j, 1) > 1, 1));
    error("retune:duplicateRecord", "%s lists serial %s more than once.", records_csv, dup);
end

if ~opts.keep_colocated
    E = E(E.category ~= "colocated", :);
end
% Separation before the family filter: the margin looks at both directions
% of a pair, and for a pair of two families the other direction is another
% family pair.
sep = double(E.(opts.column));
unsolv = E.basis == "icm_unsolvable";
if any(unsolv & ~isnan(sep))
    error("retune:nanSeparation", "%d unsolvable pairs carry a separation in %s; expected none.", nnz(unsolv & ~isnan(sep)), opts.column);
end
uns_mhz = min(opts.unsolvable_mhz, opts.ceiling_mhz);
sep(unsolv) = uns_mhz;
if any(isnan(sep))
    error("retune:nanSeparation", "%d pairs have no separation in %s and are not unsolvable.", nnz(isnan(sep)), opts.column);
end
sep(sep > opts.ceiling_mhz) = opts.ceiling_mhz;   % not min(): min(NaN, x) is x and would hide a missing value
margin = false(height(E), 1);
if opts.margin_mhz > 0
    margin = margin_pairs(E, sep, opts.margin_eval, opts.column);
    sep(margin) = min(opts.margin_mhz, opts.ceiling_mhz);
end
E.sep = sep;
E.unsolvable = unsolv;
E.margin = margin;
[ok_t, it] = ismember(E.tx_serial, R.gmf_serial);
[ok_r, ir] = ismember(E.rx_serial, R.gmf_serial);
if ~all(ok_t & ok_r)
    miss = unique([E.tx_serial(~ok_t); E.rx_serial(~ok_r)]);
    error("retune:missingRecord", "%d serials of %s are not in %s, first: %s", numel(miss), src, records_csv, miss(1));
end
keep = R.family(it) == opts.tx_family & R.family(ir) == opts.rx_family;
if ~isempty(opts.record_ids)
    keep = keep & ismember(E.tx_serial, opts.record_ids) & ismember(E.rx_serial, opts.record_ids);
end
E = E(keep, :);
it = it(keep);
ir = ir(keep);
if isempty(E)
    error("retune:noPairs", "no %s to %s pairs in %s", opts.tx_family, opts.rx_family, src);
end

d = distance(R.lat_deg(it), R.lon_deg(it), R.lat_deg(ir), R.lon_deg(ir), wgs84Ellipsoid("km"));
sep = E.sep;
unsolv = E.unsolvable;
b = discretize(d, edges);
if any(isnan(b))
    error("retune:outsideBins", "%d pairs lie beyond the last edge (%g km); end edges_km with Inf to keep them.", nnz(isnan(b)), edges(end));
end
P = table(E.pair_id, E.tx_serial, E.rx_serial, d, sep, unsolv, E.margin, b, ...
    VariableNames=["pair_id", "tx_serial", "rx_serial", "distance_km", "sep_mhz", "unsolvable", "margin", "bin"]);

% Per bin, vectorized: counts and max by accumarray, percentiles by one
% sort (group_prctile_rev1).
nb = numel(edges) - 1;
n_pairs = accumarray(b, 1, [nb 1]);
need_sep = sep > 0;
n_need = accumarray(b, double(need_sep), [nb 1]);
n_uns = accumarray(b, double(unsolv), [nb 1]);
n_mar = accumarray(b, double(P.margin), [nb 1]);
mx = accumarray(b, sep, [nb 1], @max, NaN);
p_all = group_prctile_rev1(b, sep, nb, opts.pct);
p_need = group_prctile_rev1(b(need_sep), sep(need_sep), nb, opts.pct);
pa = p_all;
pa(isnan(pa)) = 0;                              % an empty bin takes the farther bins' value
rule = flip(cummax(flip(pa)));
n_above = accumarray(b, double(sep > rule(b)), [nb 1]);
share = zeros(nb, 1);
share(n_pairs > 0) = 100 * n_need(n_pairs > 0) ./ n_pairs(n_pairs > 0);
T = table(edges(1:end-1)', edges(2:end)', n_pairs, n_need, n_uns, n_mar, share, p_all, p_need, mx, rule, n_above, ...
    VariableNames=["bin_lo_km", "bin_hi_km", "n_pairs", "n_need", "n_unsolvable", "n_margin", "share_need_pct", ...
    "p_all_mhz", "p_need_mhz", "max_mhz", "rule_mhz", "n_above_rule"]);
T.Properties.UserData = struct(pct=opts.pct, column=opts.column, tx_family=opts.tx_family, rx_family=opts.rx_family, ...
    unsolvable_mhz=uns_mhz, ceiling_mhz=opts.ceiling_mhz, edges_km=edges, margin_mhz=opts.margin_mhz);
retune_say_rev1(app, sprintf("%d %s to %s pairs in %d bins", height(P), opts.tx_family, opts.rx_family, nb));
end


function m = margin_pairs(E, sep, margin_eval, column)
% Rows of E whose pair (either direction) is 0 MHz here in both directions
% and flagged in the stricter list (one direction above 0 MHz or NaN).
if istable(margin_eval)
    M = margin_eval;
elseif string(margin_eval) ~= ""
    M = sep_distance_read_pairs_rev1(string(margin_eval), column);
else
    error("retune:margin", "margin_mhz is above 0 but no margin_eval is given.");
end
mc = double(M.(column));
flag = mc > 0 | isnan(mc);
fk = unique(pair_key(M.tx_serial(flag), M.rx_serial(flag)));
k = pair_key(E.tx_serial, E.rx_serial);
busy = unique(k(sep > 0));                      % a direction already above 0 MHz: not a margin pair
m = ismember(k, fk) & ~ismember(k, busy);
end


function k = pair_key(a, b)
% Unordered pair key (the same for a->b and b->a).
lo = a;
hi = b;
sw = a > b;
lo(sw) = b(sw);
hi(sw) = a(sw);
k = lo + "|" + hi;
end
