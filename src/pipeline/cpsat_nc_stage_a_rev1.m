function [R, m] = cpsat_nc_stage_a_rev1(app, R, P, E, m, c)
%cpsat_nc_stage_a_rev1  Stage A records of the nexrad_clear_single_move baseline.
%
%   [R, m] = cpsat_nc_stage_a_rev1(app, R, P, E, m, c) changes the records
%   R (cpsat_records_rev1) so the solve plans the ATC frequencies with every
%   NEXRAD clear of the ATC band. A NEXRAD at f limits an ATC record when
%   f >= c.nc_clear_ref_mhz and f - r < c.nc_clear_ref_mhz, with r the larger
%   of the two directed rows (E: tx, rx, required_mhz); r_max is the largest
%   r to any ATC record.
%     - NEXRAD with an ATC row that don't move today become movers in the
%       NEXRAD step (no first-goal bonus); every NEXRAD mover gets the band
%       c.nc_nexrad_band_mhz.
%     - The second goal is cleared; extra goal levels (cpsat_assign_rev1)
%       replace it: level 3 fewest limiting NEXRAD (below clear_ref + r_max,
%       weight above every possible MHz short), then fewest MHz short;
%       levels 4.. fewest ATC below each c.nc_guard_thresholds_mhz (one
%       level each); the last level fewest NEXRAD MHz above
%       c.nc_nexrad_soft_top_mhz.
%   m (masks) gets the new movers.
%
%   Built-ins: ismember, max (accumarray considered; a loop over rows is clearer).
arguments
    app %#ok<INUSA> headless-first signature
    R table
    P table
    E table
    m (1, 1) struct
    c (1, 1) struct
end
n = height(R);
id = string(R.record_id);
fam = strings(n, 1);
[~, k] = ismember(id, string(P.radar_id));
fam(:) = string(P.family(k));
nex = fam == c.nexrad_family; atc = fam == c.atc_family;
rmax = zeros(n, 1);
[~, it] = ismember(string(E.tx), id); [~, ir] = ismember(string(E.rx), id);
ok = it > 0 & ir > 0;
it = it(ok); ir = ir(ok); r = E.required_mhz(ok);
for q = 1:numel(r)
    if nex(it(q)) && atc(ir(q))
        rmax(it(q)) = max(rmax(it(q)), r(q));
    elseif atc(it(q)) && nex(ir(q))
        rmax(ir(q)) = max(rmax(ir(q)), r(q));
    end
end
nex_step = mode(R.step(nex & R.step > 0));
if isnan(nex_step), nex_step = 1; end
made = nex & R.step == 0 & rmax > 0;
R.step(made) = nex_step;
R.bonus_at_or_above_mhz(made) = NaN;
R.w_bonus(made) = 0;
mvn = nex & R.step > 0;
R.cand_lo_mhz(mvn) = c.nc_nexrad_band_mhz(1);
R.cand_hi_mhz(mvn) = c.nc_nexrad_band_mhz(2);
if isfield(c, "limits") && height(c.limits) > 0
    % Maritime limits (apply_channel_limits_rev1): a NEXRAD on a forbidden
    % channel today becomes a mover and must move.
    R = apply_channel_limits_rev1(app, R, c.limits, nexrad=nex, mover_step=nex_step, ...
        floor_mhz=c.limits_floor_mhz, band_mhz=c.nc_nexrad_band_mhz);
    mvn = nex & R.step > 0;
end
for v = ["w2_below", "w2_stay", "w2_above", "w2_over", "w2_freq"]
    if ismember(v, string(R.Properties.VariableNames)), R.(v)(:) = 0; end
end
mva = atc & R.step > 0;
cl = mvn & rmax > 0;
w_count = nnz(mvn) * (c.nc_nexrad_band_mhz(2) - c.nc_nexrad_band_mhz(1)) + 1;   % beats every MHz short
R.L3_below_mhz = strings(n, 1); R.L3_w_below = strings(n, 1);
R.L3_short_mhz = strings(n, 1); R.L3_w_short = strings(n, 1);
R.L3_below_mhz(cl) = string(c.nc_clear_ref_mhz + rmax(cl)); R.L3_w_below(cl) = string(w_count);
R.L3_short_mhz(cl) = string(c.nc_clear_ref_mhz + rmax(cl)); R.L3_w_short(cl) = "1";
lvl = 3;
for t = c.nc_guard_thresholds_mhz
    lvl = lvl + 1;
    b = "L" + lvl + "_below_mhz"; w = "L" + lvl + "_w_below";
    R.(b) = strings(n, 1); R.(w) = strings(n, 1);
    R.(b)(mva) = string(t); R.(w)(mva) = "1";
end
lvl = lvl + 1;
o = "L" + lvl + "_over_mhz"; w = "L" + lvl + "_w_over";
R.(o) = strings(n, 1); R.(w) = strings(n, 1);
R.(o)(mvn) = string(c.nc_nexrad_soft_top_mhz); R.(w)(mvn) = "1";
m.mv = m.mv | made;
m.rmax = rmax;
end
