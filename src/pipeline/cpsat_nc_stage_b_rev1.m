function R = cpsat_nc_stage_b_rev1(app, R, plan_a, m, c)
%cpsat_nc_stage_b_rev1  Stage B records of the nexrad_clear_single_move baseline.
%
%   R = cpsat_nc_stage_b_rev1(app, R, plan_a, m, c) takes the stage A
%   records R (cpsat_nc_stage_a_rev1) and the stage A plan plan_a
%   (record_id, moved, new_freq_mhz, released) and returns the stage B
%   records: every ATC record keeps the stage A result (a moved record gets
%   one candidate, its stage A frequency, and must move; a record that
%   stayed doesn't move); each NEXRAD mover moves once, from today's
%   frequency, in c.nc_floor_mhz to the top of c.nc_nexrad_band_mhz; every
%   NEXRAD switches before any ATC record (NEXRAD step 1, ATC step 2).
%   Goal levels: 3 most NEXRAD at or below c.nc_keep_at_or_below_mhz,
%   4 fewest NEXRAD MHz above c.nc_floor_mhz. The first goal's weights are
%   kept, so the core records cleared in stage A stay cleared. A record that
%   stage A kept in place is fixed in stage B and loses its keep weight
%   (hybrid runs: an optional record must be able to move).
%
%   Errors: retune:cpsatNc (plan_a doesn't cover the records).
%
%   Built-ins: ismember, regexp.
arguments
    app %#ok<INUSA> headless-first signature
    R table
    plan_a table
    m (1, 1) struct
    c (1, 1) struct
end
[ok, k] = ismember(string(R.record_id), string(plan_a.record_id));
if ~all(ok)
    error("retune:cpsatNc", "The stage A plan has no row for %d records.", nnz(~ok));
end
pa = plan_a(k, :);
n = height(R);
R = R(:, cellfun(@isempty, regexp(R.Properties.VariableNames, '^L\d+_', 'once')));    % drop stage A levels
atc = m.atc; nex = m.nex;
mvd = atc & pa.moved == 1 & pa.released == 0;
R.cand_lo_mhz(mvd) = pa.new_freq_mhz(mvd);
R.cand_hi_mhz(mvd) = pa.new_freq_mhz(mvd);
R.must_move(mvd) = 1;
stay = atc & R.step > 0 & ~mvd & pa.released == 0;
R.step(stay) = 0;
R.step(atc & R.step > 0) = 2;
% A fixed record can't be optional: a second ATC frequency that stage A
% kept in place has step 0 now, so it keeps no weight (hybrid runs, Nick,
% December 18, 2026). Built-ins: logical indexing.
if ismember("w_keep", string(R.Properties.VariableNames))
    R.w_keep(R.step == 0) = 0;
end
mvn = nex & R.step > 0;
R.step(mvn) = 1;
R.cand_lo_mhz(mvn) = c.nc_floor_mhz;
R.cand_hi_mhz(mvn) = c.nc_nexrad_band_mhz(2);
if isfield(c, "limits") && height(c.limits) > 0
    % Maritime limits again on stage B's ranges (the floor is new here).
    R = apply_channel_limits_rev1(app, R, c.limits, nexrad=nex, mover_step=1, ...
        floor_mhz=c.limits_floor_mhz, band_mhz=[c.nc_floor_mhz c.nc_nexrad_band_mhz(2)]);
    mvn = nex & R.step > 0;
end
R.L3_below_mhz = strings(n, 1); R.L3_w_below = strings(n, 1);
R.L3_below_mhz(mvn) = string(floor(c.nc_keep_at_or_below_mhz) + 1); R.L3_w_below(mvn) = "-1";
R.L4_over_mhz = strings(n, 1); R.L4_w_over = strings(n, 1);
R.L4_over_mhz(mvn) = string(c.nc_floor_mhz); R.L4_w_over(mvn) = "1";
end
