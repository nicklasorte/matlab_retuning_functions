function s = check_plan_switch_order_rev1(app, radars, edges, new_freq_mhz)
%check_plan_switch_order_rev1  Final check of a frequency plan that has a switch order.
%
%   s = check_plan_switch_order_rev1(app, radars, edges, new_freq_mhz)
%   checks a finished plan against every directed required separation,
%   replaying the switch order. It shares no code with any solver, so it
%   is an independent check of a plan from any of them.
%
%   radars        table: radar_id, moving, current_freq_mhz, switch_seq
%                 (switch position of each moving radar; NaN for fixed
%                 radars); optional radar_group (records with the same
%                 value are one radar, which switches all its frequencies
%                 together and must have one switch_seq)
%   edges         table: tx, rx (radar_id), required_mhz (one row per
%                 directed pair; no row means 0 MHz)
%   new_freq_mhz  new frequency per radar row; a fixed radar must keep its
%                 current frequency
%
%   For a row tx->rx with both ends moving (different radars):
%     sep_new_mhz    |new_tx - new_rx|, always checked
%     sep_order_mhz  the new-to-current gap the order makes binding:
%                    tx switches first (order "tx_first"): |new_tx - current_rx|
%                    rx switches first ("rx_first"):        |current_tx - new_rx|
%                    same switch_seq ("either"): the smaller of the two
%   Equal switch_seq values mean the two radars may switch in either
%   order, so a plan with every mover on one value is checked with the
%   any-order rule (the same result as check_plan_delta_f_rev1), and a
%   plan with switch_seq equal to the step checks steps in order with any
%   order inside a step. Rows with a fixed end, or between records of one
%   radar, check new to new only ("fixed" or "same_radar"). Rows between
%   two fixed radars can't change: flagged fixed_only, not counted.
%   min_sep_mhz is the smaller of the checked gaps, margin_mhz =
%   min_sep_mhz - required_mhz, and a row passes when margin_mhz >= 0.
%   today_sep_mhz and pre_existing report today's gap.
%
%   s fields: rows (table), n_rows, n_checked, n_fail, n_pre_existing,
%   all_pass, min_margin_mhz.
%
%   Errors: retune:planCheck (no switch_seq column, wrong length, a NaN or
%   infinite new frequency, a moving radar without a finite switch_seq,
%   one radar with two switch_seq values, a NaN, infinite or negative
%   required separation, unknown radar, a fixed radar moved, a row from a
%   radar to itself).
%
%   Built-ins considered: check_plan_delta_f_rev1 (any order only, so it
%   can't credit a switch order); ismember, findgroups, splitapply.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    radars table
    edges table
    new_freq_mhz (:, 1) double
end

n = height(radars);
if ~ismember("switch_seq", radars.Properties.VariableNames)
    error("retune:planCheck", "The radar table needs a switch_seq column; use check_plan_delta_f_rev1 for an any-order plan.");
end
if numel(new_freq_mhz) ~= n
    error("retune:planCheck", "Got %d new frequencies for %d radars.", numel(new_freq_mhz), n);
end
if any(~isfinite(new_freq_mhz))
    error("retune:planCheck", "New frequency is NaN or infinite for radar row(s) %s.", ...
        strjoin(string(find(~isfinite(new_freq_mhz))'), ", "));
end
if numel(unique(radars.radar_id)) ~= n
    error("retune:planCheck", "radar_id values must be unique.");
end
bad_req = ~isfinite(edges.required_mhz) | edges.required_mhz < 0;
if any(bad_req)
    error("retune:planCheck", "%d delta F rows have a NaN, infinite, or negative required separation.", sum(bad_req));
end
moving = logical(radars.moving);
cur = radars.current_freq_mhz;
seq = double(radars.switch_seq);
if any(moving & ~isfinite(seq))
    error("retune:planCheck", "Moving radar(s) without a switch_seq: rows %s.", strjoin(string(find(moving & ~isfinite(seq))'), ", "));
end
moved_fixed = ~moving & new_freq_mhz ~= cur;
if any(moved_fixed)
    error("retune:planCheck", "Fixed radar(s) given a new frequency: rows %s.", strjoin(string(find(moved_fixed)'), ", "));
end
if ismember("radar_group", radars.Properties.VariableNames)
    grp = findgroups(radars.radar_group);
else
    grp = (1:n)';
end
% One radar, one switch: its moving records share a switch_seq.
gm = grp(moving);
if ~isempty(gm)
    spread = splitapply(@(x) max(x) - min(x), seq(moving), findgroups(gm));
    if any(spread > 0)
        error("retune:planCheck", "%d radar(s) have records with different switch_seq values.", nnz(spread > 0));
    end
end
[ok_t, t] = ismember(edges.tx(:), radars.radar_id);
[ok_r, r] = ismember(edges.rx(:), radars.radar_id);
if ~all(ok_t & ok_r)
    error("retune:planCheck", "%d delta F rows name a radar that isn't in the radar table.", sum(~(ok_t & ok_r)));
end
if any(t == r)
    error("retune:planCheck", "%d delta F rows go from a radar to itself.", sum(t == r));
end

req = edges.required_mhz(:);
same_radar = grp(t) == grp(r);
both = moving(t) & moving(r) & ~same_radar;
sep_new = abs(new_freq_mhz(t) - new_freq_mhz(r));
g_tf = abs(new_freq_mhz(t) - cur(r));     % tx switched, rx not yet
g_rf = abs(cur(t) - new_freq_mhz(r));     % rx switched, tx not yet
order = repmat("fixed", numel(t), 1);
order(same_radar) = "same_radar";
sep_order = NaN(numel(t), 1);
tf = both & seq(t) < seq(r);
rf = both & seq(t) > seq(r);
ei = both & seq(t) == seq(r);
sep_order(tf) = g_tf(tf); order(tf) = "tx_first";
sep_order(rf) = g_rf(rf); order(rf) = "rx_first";
sep_order(ei) = min(g_tf(ei), g_rf(ei)); order(ei) = "either";
min_sep = min([sep_new, sep_order], [], 2, "omitnan");
margin = min_sep - req;
pass = margin >= 0;
fixed_only = ~moving(t) & ~moving(r);
today_sep = abs(cur(t) - cur(r));
pre_existing = today_sep < req;

rows = table(edges.tx(:), edges.rx(:), req, new_freq_mhz(t), new_freq_mhz(r), cur(t), cur(r), seq(t), seq(r), ...
    order, sep_new, sep_order, min_sep, margin, pass, fixed_only, same_radar, today_sep, pre_existing, ...
    VariableNames=["tx", "rx", "required_mhz", "new_tx_mhz", "new_rx_mhz", "current_tx_mhz", "current_rx_mhz", ...
    "seq_tx", "seq_rx", "order", "sep_new_mhz", "sep_order_mhz", "min_sep_mhz", "margin_mhz", "pass", ...
    "fixed_only", "same_radar", "today_sep_mhz", "pre_existing"]);
chk = ~fixed_only;
if any(chk)
    min_margin = min(margin(chk));
else
    min_margin = NaN;
end
s = struct(rows=rows, n_rows=height(rows), n_checked=sum(chk), n_fail=sum(chk & ~pass), ...
    n_pre_existing=sum(pre_existing), all_pass=all(pass(chk)), min_margin_mhz=min_margin);
end
