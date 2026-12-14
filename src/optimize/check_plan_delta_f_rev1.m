function s = check_plan_delta_f_rev1(app, radars, edges, new_freq_mhz)
%check_plan_delta_f_rev1  Final check of a frequency plan against every directed delta F row.
%
%   s = check_plan_delta_f_rev1(app, radars, edges, new_freq_mhz) checks a
%   finished plan directly against the link budget's required separations,
%   one directed row at a time. It shares no code with the GA's folded
%   edges (build_ga_problem_rev1), so it is an independent second check.
%
%   radars        table: radar_id, moving, current_freq_mhz; optional
%                 radar_group (records with the same value are one radar,
%                 which switches all its frequencies together)
%   edges         table: tx, rx (radar_id), required_mhz (one row per
%                 directed pair from the link budget; no row means 0 MHz)
%   new_freq_mhz  new frequency per radar row; a fixed radar must keep its
%                 current frequency
%
%   For each row tx->rx the separation is checked so radars can switch in
%   any order:
%     sep_new_mhz            |new_tx - new_rx|
%     sep_tx_new_rx_cur_mhz  |new_tx - current_rx|  (both move; else NaN)
%     sep_tx_cur_rx_new_mhz  |current_tx - new_rx|  (both move; else NaN)
%   When one end is fixed, its current frequency is its new one, so only
%   the new-to-new gap counts; the mover's current frequency against the
%   fixed radar is today's gap, which no plan can change. Today's gap
%   |current_tx - current_rx| is reported (today_sep_mhz) and flagged
%   pre_existing when short, but never counted against the plan
%   (reviews/red-team/2026-12-13-ga-code.md, RT-01).
%   min_sep_mhz is the smallest of them, margin_mhz = min_sep_mhz -
%   required_mhz, and the row passes when margin_mhz >= 0 (exactly equal
%   is clear). Rows between two records of one radar (same radar_group)
%   check new against new only, since the records switch together
%   (same_radar). Rows between two fixed radars can't change: they are
%   flagged fixed_only and reported, not counted against the plan.
%
%   s fields: rows (table, one row per edge, with radar_id values for tx
%   and rx, frequencies, the three separations, min_sep_mhz, margin_mhz,
%   pass, fixed_only, same_radar, today_sep_mhz, pre_existing), radars (radar_id, moving, current_freq_mhz,
%   new_freq_mhz, n_rows, min_margin_mhz, pass; rows that aren't
%   fixed-only), n_rows, n_checked, n_fail, n_fixed_only_fail,
%   n_pre_existing, all_pass, min_margin_mhz.
%
%   Errors: retune:planCheck (wrong length, a NaN or infinite new
%   frequency, a NaN, infinite, or negative required separation, unknown
%   radar, a fixed radar moved, a row from a radar to itself).
%
%   Built-ins: ismember, min with "omitnan", accumarray (per-radar
%   summary).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    radars table
    edges table
    new_freq_mhz (:, 1) double
end

n = height(radars);
if numel(new_freq_mhz) ~= n
    error("retune:planCheck", "Got %d new frequencies for %d radars.", numel(new_freq_mhz), n);
end
if any(~isfinite(new_freq_mhz))
    error("retune:planCheck", "New frequency is NaN or infinite for radar row(s) %s.", ...
        strjoin(string(find(~isfinite(new_freq_mhz))'), ", "));
end
bad_req = ~isfinite(edges.required_mhz) | edges.required_mhz < 0;
if any(bad_req)
    error("retune:planCheck", "%d delta F rows have a NaN, infinite, or negative required separation.", sum(bad_req));
end
if numel(unique(radars.radar_id)) ~= n
    error("retune:planCheck", "radar_id values must be unique; give each record of a two-frequency radar its own id and a shared radar_group.");
end
moving = logical(radars.moving);
cur = radars.current_freq_mhz;
moved_fixed = ~moving & new_freq_mhz ~= cur;
if any(moved_fixed)
    error("retune:planCheck", "Fixed radar(s) given a new frequency: rows %s.", strjoin(string(find(moved_fixed)), ", "));
end
[ok_t, t] = ismember(edges.tx(:), radars.radar_id);
[ok_r, r] = ismember(edges.rx(:), radars.radar_id);
if ~all(ok_t & ok_r)
    error("retune:planCheck", "%d delta F rows name a radar that isn't in the radar table.", sum(~(ok_t & ok_r)));
end
if any(t == r)
    error("retune:planCheck", "%d delta F rows go from a radar to itself.", sum(t == r));
end

if ismember("radar_group", radars.Properties.VariableNames)
    grp = findgroups(radars.radar_group);
else
    grp = (1:n)';
end
same_radar = grp(t) == grp(r);
req = edges.required_mhz;
sep_new = abs(new_freq_mhz(t) - new_freq_mhz(r));
both_move = moving(t) & moving(r);
sep_tn_rc = abs(new_freq_mhz(t) - cur(r));
sep_tn_rc(~both_move) = NaN;
sep_tc_rn = abs(cur(t) - new_freq_mhz(r));
sep_tc_rn(~both_move) = NaN;
sep_tn_rc(same_radar) = NaN;               % switch together: new against new only
sep_tc_rn(same_radar) = NaN;
min_sep = min([sep_new, sep_tn_rc, sep_tc_rn], [], 2, "omitnan");
margin = min_sep - req;
pass = margin >= 0;
fixed_only = ~moving(t) & ~moving(r);
today_sep = abs(cur(t) - cur(r));
pre_existing = today_sep < req;

rows = table(edges.tx, edges.rx, req, new_freq_mhz(t), new_freq_mhz(r), cur(t), cur(r), ...
    sep_new, sep_tn_rc, sep_tc_rn, min_sep, margin, pass, fixed_only, same_radar, today_sep, pre_existing, ...
    VariableNames=["tx", "rx", "required_mhz", "new_tx_mhz", "new_rx_mhz", "current_tx_mhz", "current_rx_mhz", ...
    "sep_new_mhz", "sep_tx_new_rx_cur_mhz", "sep_tx_cur_rx_new_mhz", "min_sep_mhz", "margin_mhz", "pass", "fixed_only", ...
    "same_radar", "today_sep_mhz", "pre_existing"]);

chk = ~fixed_only;
idx = [reshape(t(chk), [], 1); reshape(r(chk), [], 1)];   % column shape even when nothing is checked
m2 = [reshape(margin(chk), [], 1); reshape(margin(chk), [], 1)];
n_rows = accumarray(idx, 1, [n 1]);
min_m = accumarray(idx, m2, [n 1], @min, NaN);
rad = table(radars.radar_id, moving, cur, new_freq_mhz, n_rows, min_m, ~(min_m < 0), ...
    VariableNames=["radar_id", "moving", "current_freq_mhz", "new_freq_mhz", "n_rows", "min_margin_mhz", "pass"]);

checked_margin = margin(chk);
if isempty(checked_margin)
    min_margin = NaN;
else
    min_margin = min(checked_margin);
end
s = struct(rows=rows, radars=rad, n_rows=height(rows), n_checked=sum(chk), n_fail=sum(chk & ~pass), ...
    n_fixed_only_fail=sum(fixed_only & ~pass), n_pre_existing=sum(pre_existing), all_pass=all(pass(chk)), min_margin_mhz=min_margin);
end
