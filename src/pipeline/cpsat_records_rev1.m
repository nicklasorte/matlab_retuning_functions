function [R, m] = cpsat_records_rev1(app, P, c)
%cpsat_records_rev1  CP-SAT records (goals and bands) for the step 3 problem.
%
%   [R, m] = cpsat_records_rev1(app, P, c) turns the record table P
%   (cpsat_problem_rev1) and the CP-SAT settings c into the records table
%   cpsat_assign_rev1 takes, and the masks m (core, nex, atc, mv, w_core).
%
%   Movers: P.mover, plus (c.waterfall) every ATC record in
%   c.waterfall_band_mhz; without the waterfall, ATC at or above
%   c.avoid_below_mhz stays unless a record of its radar moves. With
%   c.nexrad_fixed, no NEXRAD record moves (each keeps its frequency). Core
%   records (movers in c.core_band_mhz today) count in the first goal.
%   With c.atc_emission_band_mhz, each ATC record's band is its radar
%   type's row of c.atc_range (atc_channel_range_rev1) within
%   c.atc_band_mhz, and an ATC record outside its range today moves and
%   counts as core
%   (m.core; m.edge_only for the ones outside c.core_band_mhz). Clearing
%   one record of c.core_band_mhz outweighs clearing every edge-only
%   record, so a radar isn't left in that band to move one off its edge.
%   First goal, ranked by weights: core records cleared (w_core); with
%   c.hybrid, second records kept (w_keep_hybrid); NEXRAD at or above
%   c.bonus_at_mhz (w_bonus); fewest ATC below c.avoid_below_mhz (w_below).
%   Second goal guard_nex_top (the guard band leaves the first goal): fewest
%   ATC ending in core top to avoid_below (moved there or staying), then
%   fewest NEXRAD above nexrad_soft_top_mhz, then fewest MHz above it.
%   Each level's largest total must stay below one unit of the level above.
%
%   Errors: retune:cpsatRecords (weights don't rank, or a mover has no step).
%
%   Built-ins: ismember, mode, unique.
arguments
    app %#ok<INUSA> headless-first signature
    P table
    c (1, 1) struct
end
n = height(P);
nex = P.family == c.nexrad_family;
atc = P.family == c.atc_family;
cur = P.current_freq_mhz;
mv = P.mover == 1;
g = string(P.radar_group);
if c.waterfall
    mv(atc & cur >= c.waterfall_band_mhz(1) & cur < c.waterfall_band_mhz(2)) = true;
else
    low = atc & cur < c.avoid_below_mhz & mv;
    mv(atc & cur >= c.avoid_below_mhz & ~ismember(g, g(low))) = false;
end
if isfield(c, "nexrad_fixed") && c.nexrad_fixed
    mv(nex) = false;                            % NEXRAD on today's frequencies (Nick, December 21, 2026)
end
core = mv & cur >= c.core_band_mhz(1) & cur < c.core_band_mhz(2);
lo = c.atc_band_mhz(1) * atc + c.nexrad_band_mhz(1) * nex;
hi = c.atc_band_mhz(2) * atc + c.nexrad_band_mhz(2) * nex;
edge_only = false(n, 1);
if isfield(c, "atc_emission_band_mhz") && all(isfinite(c.atc_emission_band_mhz))
    if ~isfield(c, "atc_range") || height(c.atc_range) == 0
        error("retune:cpsatRecords", "atc_emission_band_mhz needs the channel range of each radar type (atc_range).");
    end
    [ok, k] = ismember(string(P.radar_type(atc)), c.atc_range.radar_type);
    if ~all(ok)
        error("retune:cpsatRecords", "%d ATC records have a radar type with no channel range.", nnz(~ok));
    end
    r_lo = c.atc_range.lo_mhz(k); r_hi = c.atc_range.hi_mhz(k);
    out = false(n, 1);
    % from the edges, not the whole-MHz range: a radar on a half channel can be inside
    out(atc) = cur(atc) - c.atc_range.half_lo_mhz(k) < c.atc_emission_band_mhz(1) - 1e-9 | ...
        cur(atc) + c.atc_range.half_hi_mhz(k) > c.atc_emission_band_mhz(2) + 1e-9;
    edge_only = out & ~core;
    mv = mv | out;
    core = core | out;
    lo(atc) = max(lo(atc), r_lo);
    hi(atc) = min(hi(atc), r_hi);
end
w_core = c.w_core; w_keep = 0;
if c.hybrid
    w_core = c.w_core_hybrid; w_keep = c.w_keep_hybrid;
end
stp = P.step;
atc_step = mode(stp(atc & P.mover == 1 & stp > 0));
if isnan(atc_step), atc_step = max([stp; 1]); end
stp(mv & atc & stp == 0) = atc_step;
switch c.step_order
    case "atc_first",    stp(mv & atc) = 1; stp(mv & nex) = 2;
    case "nexrad_first", stp(mv & nex) = 1; stp(mv & atc) = 2;
end
if any(mv & stp == 0)
    error("retune:cpsatRecords", "%d moving records have no step.", nnz(mv & stp == 0));
end
R = table(P.radar_id, g, stp .* mv, cur, lo, hi, ...
    VariableNames=["record_id", "group", "step", "current_freq_mhz", "cand_lo_mhz", "cand_hi_mhz"]);
R.w_move = w_core * (core * (1 + nnz(edge_only)) - edge_only * nnz(edge_only));    % core band records above every edge-only one together
R.bonus_at_or_above_mhz = NaN(n, 1); R.bonus_at_or_above_mhz(nex & mv) = c.bonus_at_mhz;
R.w_bonus = c.w_bonus * (nex & mv);
R.penalty_below_mhz = NaN(n, 1); R.penalty_below_mhz(atc & mv) = c.avoid_below_mhz;
R.w_penalty = c.w_below * (atc & mv);
R.must_move = double(c.must_move_optional & mv & cur >= c.core_band_mhz(2) & cur < c.avoid_below_mhz);
if c.goal2 == "guard_nex_top"
    R.penalty_below_mhz(:) = NaN;
    R.w_penalty(:) = 0;
    R.w2_below = c.w2_atc_guard * (atc & mv);
    R.thr2_below_mhz = NaN(n, 1); R.thr2_below_mhz(atc & mv) = c.avoid_below_mhz;
    R.w2_stay = -c.w2_atc_guard * (atc & mv & cur >= c.core_band_mhz(2) & cur < c.avoid_below_mhz);
    R.w2_above = c.w2_nexrad_above * (nex & mv);
    R.thr2_at_or_above_mhz = NaN(n, 1); R.thr2_at_or_above_mhz(nex & mv) = floor(c.nexrad_soft_top_mhz) + 1;
    R.w2_over = c.w2_nexrad_mhz_above * (nex & mv);
    R.thr2_over_mhz = NaN(n, 1); R.thr2_over_mhz(nex & mv) = c.nexrad_soft_top_mhz;
    n_nex = nnz(nex & mv);
    mhz_total = c.w2_nexrad_mhz_above * n_nex * max(c.nexrad_band_mhz(2) - c.nexrad_soft_top_mhz, 0);
    if ~(mhz_total < c.w2_nexrad_above && c.w2_nexrad_above * n_nex + mhz_total < c.w2_atc_guard)
        error("retune:cpsatRecords", "Second-goal weights don't rank strictly (%d NEXRAD movers).", n_nex);
    end
end
R.w_keep = zeros(n, 1);
if c.hybrid
    optional = false(n, 1);
    for q = unique(g(atc & mv))'
        k = find(g == q & atc & mv);
        if numel(k) > 1
            [~, lo_k] = min(cur(k));
            optional(k(setdiff(1:numel(k), lo_k))) = true;
        end
    end
    R.w_keep(optional) = w_keep;
end
n_opt = nnz(R.w_keep > 0);
bonus_total = c.w_bonus * nnz(nex & mv);
below_total = sum(R.w_penalty);
ok = below_total < c.w_bonus && w_keep * n_opt + bonus_total + below_total < w_core;
if c.hybrid
    ok = ok && bonus_total + below_total < w_keep;
end
if ~ok
    error("retune:cpsatRecords", "First-goal weights don't rank strictly (%d optional records, %d NEXRAD and %d ATC movers).", ...
        n_opt, nnz(nex & mv), nnz(atc & mv));
end
m = struct(core=core, edge_only=edge_only, nex=nex, atc=atc, mv=mv, w_core=w_core);
end
