function V = check_atc_edges_rev1(app, P, curves, band_mhz, level_db, may_stay)
%check_atc_edges_rev1  Whether each radar's fundamental is inside a band at its final frequency.
%
%   V = check_atc_edges_rev1(app, P, curves, band_mhz, level_db, may_stay) returns
%   one row per record of P (radar_id, radar_type, final_freq_mhz; NaN for
%   a released record, which gets no row): radar_id, radar_type,
%   final_freq_mhz, edge_lo_mhz, edge_hi_mhz (the edges of the
%   fundamental, atc_channel_range_rev1), att_lo_db, att_hi_db (the
%   emission curve at each band edge) and inside.
%
%   inside comes from the curve, not from the channel range the solver was
%   given: the tuned frequency is in the band, and at and beyond each band
%   edge the curve is at least level_db down.
%
%   may_stay  record ids that may be outside (core records the plan left in
%   place). Errors: retune:cpsatStep3 when any other record is outside.
%
%   Built-ins: interp1, groupsummary, ismember.
arguments
    app
    P table
    curves table
    band_mhz (1, 2) double {mustBeFinite}
    level_db (1, 1) double {mustBePositive, mustBeFinite}
    may_stay (:, 1) string
end
P = P(isfinite(P.final_freq_mhz), :);
typ = string(P.radar_type); f = P.final_freq_mhz;
n = height(P);
lo = NaN(n, 1); hi = NaN(n, 1);
W = table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_type", "half_lo_mhz", "half_hi_mhz"]);
if n > 0
    W = atc_channel_range_rev1(app, curves, typ, [-1e6 1e6], level_db);    % the widths only
end
for t = unique(typ)'
    c = groupsummary(curves(string(curves.radar_type) == t, ["delta_f_mhz", "attenuation_db"]), "delta_f_mhz", "min");
    m = typ == t;
    lo(m) = least(c.delta_f_mhz, c.min_attenuation_db, band_mhz(1) - f(m), -1);
    hi(m) = least(c.delta_f_mhz, c.min_attenuation_db, band_mhz(2) - f(m), 1);
end
[~, k] = ismember(typ, W.radar_type);
V = table(string(P.radar_id), typ, f, f - W.half_lo_mhz(k), f + W.half_hi_mhz(k), lo, hi, ...
    f >= band_mhz(1) & f <= band_mhz(2) & lo >= level_db - 1e-6 & hi >= level_db - 1e-6, ...
    VariableNames=["radar_id", "radar_type", "final_freq_mhz", "edge_lo_mhz", "edge_hi_mhz", "att_lo_db", "att_hi_db", "inside"]);
bad = setdiff(V.radar_id(~V.inside), may_stay);
if ~isempty(bad)
    error("retune:cpsatStep3", "%d ATC records end outside %g-%g MHz but aren't core records left in place (first: %s).", ...
        numel(bad), band_mhz(1), band_mhz(2), bad(1));
end
end

function a = least(x, y, d, s)
% Smallest attenuation at offset d and farther out on side s (-1 below, 1 above).
a = zeros(numel(d), 1);
for k = 1:numel(d)
    if d(k) * s <= 0, continue, end        % the band edge is on the wrong side of the tuned frequency
    at = interp1(x, y, d(k));               % NaN past the last point
    a(k) = min([at; y(x * s >= d(k) * s)]);
    if isnan(a(k))                          % edge past the curve: its last point
        [~, e] = max(x * s);
        a(k) = y(e);
    end
end
end
