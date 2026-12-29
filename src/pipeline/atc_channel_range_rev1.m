function r = atc_channel_range_rev1(app, curves, radar_types, band_mhz, level_db)
%atc_channel_range_rev1  Lowest and highest whole-MHz channel that keep each radar's fundamental inside a band.
%
%   r = atc_channel_range_rev1(app, curves, radar_types, band_mhz,
%   level_db) reads each type's two-sided emission curve and returns one
%   row per type in radar_types (unique, in the order given):
%     radar_type
%     half_lo_mhz, half_hi_mhz  distance from the tuned frequency to the
%                   lower and upper edge of the fundamental: the outermost
%                   offset where the curve is less than level_db down,
%                   linear in dB between the curve's points
%     lo_mhz, hi_mhz  lowest and highest whole-MHz tuned frequency with
%                   both edges inside band_mhz = [lo hi]
%
%   curves  table: radar_type, delta_f_mhz (0 at the tuned frequency),
%           attenuation_db (positive dB below the peak)
%
%   Errors: retune:atcBandEdge (no curve, a curve without a point at 0 MHz
%   or that never gets level_db down on a side, or no channel that fits).
%
%   Built-ins: sortrows, ceil, floor; interp1 considered, but it can't
%   invert a curve with flat steps.
arguments
    app %#ok<INUSA> headless-first signature
    curves table
    radar_types (:, 1) string
    band_mhz (1, 2) double {mustBeFinite}
    level_db (1, 1) double {mustBePositive, mustBeFinite}
end
t = unique(radar_types, "stable");
h = NaN(numel(t), 2);
for k = 1:numel(t)
    m = string(curves.radar_type) == t(k);
    off = double(curves.delta_f_mhz(m)); att = double(curves.attenuation_db(m));
    if isempty(off) || any(~isfinite([off; att])) || ~any(off == 0 & att < level_db)
        error("retune:atcBandEdge", "Radar type %s needs an emission curve with a point at 0 MHz less than %g dB down.", t(k), level_db);
    end
    h(k, 1) = half_width(-off(off <= 0), att(off <= 0), level_db, t(k), "below");
    h(k, 2) = half_width(off(off >= 0), att(off >= 0), level_db, t(k), "above");
end
tol = 1e-9;      % an edge exactly on the band edge is inside
r = table(t, h(:, 1), h(:, 2), ceil(band_mhz(1) + h(:, 1) - tol), floor(band_mhz(2) - h(:, 2) + tol), ...
    VariableNames=["radar_type", "half_lo_mhz", "half_hi_mhz", "lo_mhz", "hi_mhz"]);
bad = r.lo_mhz > r.hi_mhz;
if any(bad)
    error("retune:atcBandEdge", "No channel keeps the fundamental of %s inside %g-%g MHz.", strjoin(t(bad), ", "), band_mhz(1), band_mhz(2));
end
end

function w = half_width(o, a, level, name, side)
p = sortrows([o, a]);
i = find(p(:, 2) < level, 1, "last");
if i == height(p)
    error("retune:atcBandEdge", "The emission curve of %s doesn't get %g dB down %s the tuned frequency.", name, level, side);
end
w = p(i, 1) + (level - p(i, 2)) / (p(i + 1, 2) - p(i, 2)) * (p(i + 1, 1) - p(i, 1));
end
