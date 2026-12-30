function [R, S] = plan_aggregate_check_rev1(app, plan, gmf, ev, curves, duty, level_db)
%plan_aggregate_check_rev1  Aggregate I/N at every radar of a finished plan, from all other radars together.
%
%   [R, S] = plan_aggregate_check_rev1(app, plan, gmf, ev, curves, duty,
%   level_db) adds, at every receiving radar, the interference of every
%   other radar on the air at its planned frequency, and compares the sum
%   with level_db. It changes nothing in the plan.
%
%     I/N of one interferer = i_n_no_fdr_db - pathloss_change_db - FDR(planned separation)
%     aggregate I/N         = 10*log10(sum(10^(I/N / 10)))
%
%   The noise power is the receiver's, so adding the ratios is the same as
%   adding watts and dividing by the noise.
%
%   plan    table: radar_id (record serial), new_freq_mhz, and optionally
%           released (1: off the air, left out)
%   gmf     step 1 table: gmf_serial, site_id, radar_type, location_key
%           (records with the same three are one radar), family, and
%           optionally not_simultaneous_group ("" for none)
%   ev      the link budget's evaluated pairs: tx_serial, rx_serial,
%           tx_type, rx_type, i_n_no_fdr_db, fdr_current_db (FDR at
%           today's separation), and pathloss_change_db (path loss at the
%           reliability wanted minus the path loss in i_n_no_fdr_db). A
%           pair with no i_n_no_fdr_db isn't in the sum.
%   curves  FDR curves (fdr_type_pairs_rev1): tx_type, rx_type,
%           delta_f_mhz, fdr_db; past the last point the last value holds
%   duty    table: radar_type, duty (share of time the transmitter is on)
%   level_db  aggregate I/N level (dB); at the level passes
%
%   Peak and average: aggregate_db adds the link budget's own powers
%   (peak power), as if every pulse overlapped. aggregate_average_db
%   lowers each interferer by its duty cycle first.
%
%   The coupling is the link budget's own value for each pair, as if every
%   interferer reached it at once, so each sum is a high estimate.
%
%   Two-frequency radars: an interferer counts once, at its worse record;
%   a receiver's largest interferer and its sum are each the worse of its
%   records. Of the interferers that share a
%   not_simultaneous_group, only the strongest counts. They never count
%   at each other.
%
%   R  one row per radar on the air; a radar that nothing reaches has NaN
%      and status met:
%        rx_serial, radar_type, family, n_interferers
%        largest_db, aggregate_db   peak power
%        sum_adds_db    the sum minus the largest interferer at the same record
%        n_for_90pct    interferers that make 90 percent of the peak sum
%        peak_status    met, one_interferer (the largest one is over by
%                       itself), or sum_only
%        largest_average_db, aggregate_average_db, average_status
%        today_db, today_average_db   today's frequencies, every record,
%                       released ones included
%        today_same_records_db, today_same_records_average_db   today's
%                       frequencies, only the records the plan keeps
%        change_db, change_average_db   plan minus today, same records, so
%                       releasing a channel isn't counted as a frequency gain
%        top_contributors, top_contributors_average   the five largest and
%                       their share of the peak and the average sum
%   S  struct of counts: n_radars, level_db, n_peak_ and n_average_
%      one_interferer, sum_only, over_today, over_today_same_records; the
%      median, 90th percentile and maximum of sum_adds_db;
%      max_aggregate_db, max_aggregate_average_db; n_pairs_summed and
%      n_pairs_not_summed (directed record pairs on the air with no I/N,
%      for example outside the link budget's screen)
%
%   Errors: retune:planAggregate.
%
%   Built-ins: findgroups, accumarray, interp1, ismember, sortrows, prctile.
arguments
    app %#ok<INUSA> headless-first signature
    plan table
    gmf table
    ev table
    curves table
    duty table
    level_db (1, 1) double {mustBeFinite}
end
need(plan, ["radar_id", "new_freq_mhz"], "plan");
need(gmf, ["gmf_serial", "site_id", "radar_type", "location_key", "family"], "gmf");
need(ev, ["tx_serial", "rx_serial", "tx_type", "rx_type", "i_n_no_fdr_db", "fdr_current_db", "pathloss_change_db"], "evaluated pairs");
need(curves, ["tx_type", "rx_type", "delta_f_mhz", "fdr_db"], "FDR curves");
need(duty, ["radar_type", "duty"], "duty cycle");
if any(~(duty.duty > 0 & duty.duty <= 1))
    error("retune:planAggregate", "A duty cycle must be above 0 and at most 1.");
end

ser = string(gmf.gmf_serial);
radar = findgroups(gmf.site_id, string(gmf.radar_type), string(gmf.location_key));
[in_gmf, kp] = ismember(string(plan.radar_id), ser);
if ~all(in_gmf)
    error("retune:planAggregate", "%d plan records aren't in the step 1 table.", nnz(~in_gmf));
end
on = true(height(plan), 1);
if ismember("released", string(plan.Properties.VariableNames))
    on = double(plan.released) ~= 1;
end
if any(~isfinite(plan.new_freq_mhz(on)))
    error("retune:planAggregate", "%d plan records on the air have no frequency.", nnz(~isfinite(plan.new_freq_mhz(on))));
end
fin = NaN(numel(ser), 1);                 % planned frequency per step 1 record; NaN: off the air
fin(kp(on)) = plan.new_freq_mhz(on);
air = false(max(radar), 1);
air(radar(kp(on))) = true;
per = accumarray(radar(kp(on)), 1);
n_pairs = sum(per)^2 - sum(per.^2);       % directed record pairs between two radars on the air
together = -radar;                        % interferers with one value here never add up
if ismember("not_simultaneous_group", string(gmf.Properties.VariableNames))
    ns = strtrim(fillmissing(string(gmf.not_simultaneous_group), "constant", ""));
    together(ns ~= "") = findgroups(ns(ns ~= ""));
end

[a, it] = ismember(string(ev.tx_serial), ser);
[b, ir] = ismember(string(ev.rx_serial), ser);
q = a & b & isfinite(ev.i_n_no_fdr_db);
ev = ev(q, :); it = it(q); ir = ir(q);
q = radar(it) ~= radar(ir) & together(it) ~= together(ir) & air(radar(it)) & air(radar(ir));
ev = ev(q, :); it = it(q); ir = ir(q);
n_summed = nnz(isfinite(fin(it)) & isfinite(fin(ir)));
if any(~isfinite(ev.pathloss_change_db))
    error("retune:planAggregate", "%d pairs in the link budget have no path loss at the reliability wanted.", nnz(~isfinite(ev.pathloss_change_db)));
end
if any(~isfinite(ev.fdr_current_db))
    error("retune:planAggregate", "%d pairs have no FDR at today's separation.", nnz(~isfinite(ev.fdr_current_db)));
end
[hd, kd] = ismember(string(ev.tx_type), string(duty.radar_type));
if ~all(hd)
    error("retune:planAggregate", "No duty cycle for %s.", strjoin(unique(string(ev.tx_type(~hd))), ", "));
end
duty_db = 10*log10(duty.duty(kd));

planned = abs(fin(it) - fin(ir));
fdr = NaN(height(ev), 1);
key = string(ev.tx_type) + "|" + string(ev.rx_type);
ckey = string(curves.tx_type) + "|" + string(curves.rx_type);
[g, names] = findgroups(key);
for k = 1:numel(names)
    c = curves(ckey == names(k), :);
    if height(c) < 2
        error("retune:planAggregate", "No FDR curve for %s.", names(k));
    end
    r = g == k;
    fdr(r) = interp1(c.delta_f_mhz, c.fdr_db, min(planned(r), max(c.delta_f_mhz), "includenan"));
end
base = ev.i_n_no_fdr_db - ev.pathloss_change_db;
P = add_up(base - fdr, zeros(size(base)), it, ir, radar, together);
A = add_up(base - fdr, duty_db, it, ir, radar, together);
P0 = add_up(base - ev.fdr_current_db, zeros(size(base)), it, ir, radar, together);
A0 = add_up(base - ev.fdr_current_db, duty_db, it, ir, radar, together);
% Today with only the plan's records on the air: the like-for-like change.
both = isfinite(fdr);                     % both records on the air in the plan
now1 = base - ev.fdr_current_db;
now1(~both) = NaN;
P1 = add_up(now1, zeros(size(base)), it, ir, radar, together);
A1 = add_up(now1, duty_db, it, ir, radar, together);

ra = find(air);
kon = kp(on);
[~, f1] = unique(radar(kon), "first");    % sorted by radar, as ra is
rec = kon(f1);
R = table(ser(rec), string(gmf.radar_type(rec)), string(gmf.family(rec)), VariableNames=["rx_serial", "radar_type", "family"]);
R.n_interferers = P.n(ra);
R.largest_db = P.largest(ra);
R.aggregate_db = P.total(ra);
R.sum_adds_db = P.adds(ra);
R.n_for_90pct = P.n90(ra);
R.peak_status = status(R.largest_db, R.aggregate_db, level_db);
R.largest_average_db = A.largest(ra);
R.aggregate_average_db = A.total(ra);
R.average_status = status(R.largest_average_db, R.aggregate_average_db, level_db);
R.today_db = P0.total(ra);
R.today_average_db = A0.total(ra);
R.today_same_records_db = P1.total(ra);
R.today_same_records_average_db = A1.total(ra);
R.change_db = R.aggregate_db - R.today_same_records_db;
R.change_average_db = R.aggregate_average_db - R.today_same_records_average_db;
R.top_contributors = top_text(P, ser, ra);
R.top_contributors_average = top_text(A, ser, ra);
R = sortrows(R, "rx_serial");

S = struct(n_radars=height(R), level_db=level_db, ...
    n_peak_one_interferer=nnz(R.peak_status == "one_interferer"), n_peak_sum_only=nnz(R.peak_status == "sum_only"), ...
    n_average_one_interferer=nnz(R.average_status == "one_interferer"), n_average_sum_only=nnz(R.average_status == "sum_only"), ...
    n_peak_over_today=nnz(R.today_db > level_db + 1e-9), n_average_over_today=nnz(R.today_average_db > level_db + 1e-9), ...
    n_peak_over_today_same_records=nnz(R.today_same_records_db > level_db + 1e-9), ...
    n_average_over_today_same_records=nnz(R.today_same_records_average_db > level_db + 1e-9), ...
    sum_adds_median_db=prctile(R.sum_adds_db, 50), sum_adds_p90_db=prctile(R.sum_adds_db, 90), sum_adds_max_db=max(R.sum_adds_db), ...
    max_aggregate_db=max(R.aggregate_db), max_aggregate_average_db=max(R.aggregate_average_db), ...
    n_pairs_summed=n_summed, n_pairs_not_summed=n_pairs - n_summed);
end

function t = top_text(O, ser, ra)
% The largest contributors of each radar and their share of its sum.
t = strings(numel(ra), 1);
for k = 1:numel(ra)
    t(k) = strjoin(ser(O.top_rec{ra(k)}) + compose(" (%.1f%%)", 100*O.top_share{ra(k)}), "; ");
end
end

function O = add_up(i_n, shift_db, it, ir, radar, together)
% Sum over interferers for each receiving record, then the worse record of
% each receiving radar. O holds one value per radar number.
nr = max(radar);
O = struct(n=zeros(nr, 1), largest=NaN(nr, 1), total=NaN(nr, 1), adds=NaN(nr, 1), n90=zeros(nr, 1), top_rec={cell(nr, 1)}, top_share={cell(nr, 1)});
v = find(isfinite(i_n));                  % both records on the air
x = i_n(v) + shift_db(v);
% The strongest record of each interferer (or group that never operates
% together), at each receiving record.
[~, o] = sortrows([ir(v), together(it(v)), -x]);
v = v(o); x = x(o);
[~, first] = unique([ir(v), together(it(v))], "rows", "stable");
v = v(first); x = x(first);
w = 10.^(x/10);
[~, o] = sortrows([ir(v), -w]);
v = v(o); x = x(o); w = w(o);
[rr, first, grp] = unique(ir(v), "stable");   % one block per receiving record, strongest first
tot = accumarray(grp, w);
cnt = accumarray(grp, 1);
for k = 1:numel(rr)
    j = radar(rr(k));
    O.largest(j) = max(O.largest(j), x(first(k)));
    if O.n(j) > 0 && 10*log10(tot(k)) <= O.total(j)
        continue
    end
    b = first(k):first(k) + cnt(k) - 1;
    share = w(b)/tot(k);
    t = b(1:min(5, cnt(k)));
    O.n(j) = cnt(k);
    O.total(j) = 10*log10(tot(k));
    O.adds(j) = O.total(j) - x(b(1));
    O.n90(j) = find(cumsum(share) >= 0.9 - 1e-12, 1);
    O.top_rec{j} = it(v(t));
    O.top_share{j} = share(1:numel(t));
end
end

function s = status(largest, total, level)
s = repmat("met", numel(total), 1);
s(total > level + 1e-9) = "sum_only";
s(largest > level + 1e-9) = "one_interferer";
end

function need(T, cols, what)
% Stop when a table lacks a column.
miss = setdiff(cols, string(T.Properties.VariableNames), "stable");
if ~isempty(miss)
    error("retune:planAggregate", "The %s table needs columns %s.", what, strjoin(miss, ", "));
end
end
