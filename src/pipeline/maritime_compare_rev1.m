function C = maritime_compare_rev1(app, R, L, opts)
%MARITIME_COMPARE_REV1 Compare each record's forbidden channels with its frequencies.
%   C = MARITIME_COMPARE_REV1(app, R, L, band_mhz=[lo hi]) compares the
%   records R with the per-record forbidden channels L (for example the
%   maritime NEXRAD limits) on 1 MHz channels lo:hi.
%
%   R: record_id, current_freq_mhz, and optionally planned_freq_mhz (a
%      plan's new frequency). One row per record.
%   L: record_id, forbid_lo_mhz, forbid_hi_mhz (inclusive MHz; several rows
%      per record allowed), and optionally case_id (one set of limits per
%      case, for example one per protection criterion).
%
%   C has one row per case and record (cases in order, records in R's
%   order): case_id, record_id, current_freq_mhz, n_ranges,
%   forbidden_ranges ("lo-hi;lo-hi"), current_forbidden, n_allowed (allowed
%   channels in the band), lowest_allowed_mhz, highest_allowed_mhz,
%   cutoff_mhz, nearest_allowed_mhz, move_mhz, status, and, when R has
%   planned_freq_mhz, planned_freq_mhz and planned_forbidden.
%
%     cutoff_mhz           highest channel below the record's lowest
%                          forbidden channel in the band (the top it may
%                          transmit on below the first range); hi when the
%                          record has no limit; NaN when the lowest
%                          forbidden channel is the band floor
%     nearest_allowed_mhz  the current frequency when it isn't forbidden;
%                          otherwise the allowed band channel nearest to it
%                          (a tie goes to the lower channel); NaN with no
%                          allowed channel
%     move_mhz             nearest_allowed_mhz - current_freq_mhz
%     status               first that applies: "no limit" (no rows),
%                          "no channel" (no allowed channel in the band),
%                          "must move" (current frequency forbidden),
%                          "allowed today"
%
%   Name-value options:
%     band_mhz  [lo hi] channel band (MHz), required
%     case_ids  cases to report (default: the case_id values of L in order
%               of first appearance; "" when L has no case_id). A listed
%               case with no rows reports every record as "no limit".
%
%   Errors: retune:limits (a repeated record in R, a limit row for a record
%   that isn't in R, a bad range, a bad band).
%   Built-ins: ismember, unique, any over a logical channel mask (a 301-
%   element mask per record is simpler than interval arithmetic; considered
%   intersect and setdiff on channel lists, which give the same result).
arguments
    app %#ok<INUSA> headless-first signature
    R table
    L table
    opts.band_mhz (1, 2) double {mustBeFinite}
    opts.case_ids (1, :) string = strings(1, 0)
end
lo = opts.band_mhz(1); hi = opts.band_mhz(2);
if lo > hi || lo ~= round(lo) || hi ~= round(hi)
    error("retune:limits", "band_mhz must be whole MHz with lo <= hi (got %g-%g).", lo, hi);
end
need_r = ["record_id", "current_freq_mhz"];
need_l = ["record_id", "forbid_lo_mhz", "forbid_hi_mhz"];
if ~all(ismember(need_r, string(R.Properties.VariableNames))) || ~all(ismember(need_l, string(L.Properties.VariableNames)))
    error("retune:limits", "R needs %s; L needs %s.", strjoin(need_r, ", "), strjoin(need_l, ", "));
end
rid = strtrim(string(R.record_id));
if numel(unique(rid)) ~= numel(rid)
    error("retune:limits", "R has repeated records.");
end
lid = strtrim(string(L.record_id));
miss = ~ismember(lid, rid);
if any(miss)
    error("retune:limits", "%d limit rows name records that aren't in R (first: %s).", nnz(miss), lid(find(miss, 1)));
end
flo = double(L.forbid_lo_mhz); fhi = double(L.forbid_hi_mhz);
if any(~isfinite(flo) | ~isfinite(fhi) | flo > fhi)
    error("retune:limits", "Limit rows need finite forbid_lo_mhz <= forbid_hi_mhz.");
end
has_case = ismember("case_id", string(L.Properties.VariableNames));
if has_case
    lcase = string(L.case_id);
else
    lcase = repmat("", height(L), 1);
end
cases = opts.case_ids;
if isempty(cases)
    cases = unique(lcase, "stable")';
    if isempty(cases), cases = ""; end
end
has_plan = ismember("planned_freq_mhz", string(R.Properties.VariableNames));
cur = double(R.current_freq_mhz);
ch = (lo:hi)';
n = numel(rid); nc = numel(cases);
parts = cell(nc, 1);
for k = 1:nc
    in_case = lcase == cases(k);
    n_ranges = zeros(n, 1); ranges = strings(n, 1); cur_forb = false(n, 1);
    n_allowed = zeros(n, 1); low_a = NaN(n, 1); high_a = NaN(n, 1);
    cutoff = NaN(n, 1); near = NaN(n, 1); status = strings(n, 1);
    plan_forb = false(n, 1);
    for i = 1:n
        sel = in_case & lid == rid(i);
        a = flo(sel); b = fhi(sel);
        [a, o] = sort(a); b = b(o);
        n_ranges(i) = numel(a);
        ranges(i) = strjoin(compose("%g-%g", [a b]), ";");
        forb = any(ch' >= a & ch' <= b, 1)';      % channels x 1
        allowed = ch(~forb);
        n_allowed(i) = numel(allowed);
        cur_forb(i) = any(cur(i) >= a & cur(i) <= b);
        if has_plan
            p = double(R.planned_freq_mhz(i));
            plan_forb(i) = any(p >= a & p <= b);
        end
        if ~isempty(allowed)
            low_a(i) = allowed(1); high_a(i) = allowed(end);
        end
        first_forb = ch(find(forb, 1));
        if isempty(first_forb)
            cutoff(i) = hi;
        elseif first_forb > lo
            cutoff(i) = first_forb - 1;
        end
        if ~cur_forb(i)
            near(i) = cur(i);
        elseif ~isempty(allowed)
            [~, j] = min(abs(allowed - cur(i)));   % first minimum = lower channel on a tie
            near(i) = allowed(j);
        end
        if n_ranges(i) == 0
            status(i) = "no limit";
        elseif n_allowed(i) == 0
            status(i) = "no channel";
            near(i) = NaN;
        elseif cur_forb(i)
            status(i) = "must move";
        else
            status(i) = "allowed today";
        end
    end
    T = table(repmat(cases(k), n, 1), rid, cur, n_ranges, ranges, cur_forb, n_allowed, low_a, high_a, ...
        cutoff, near, near - cur, status, VariableNames=["case_id", "record_id", "current_freq_mhz", "n_ranges", ...
        "forbidden_ranges", "current_forbidden", "n_allowed", "lowest_allowed_mhz", "highest_allowed_mhz", ...
        "cutoff_mhz", "nearest_allowed_mhz", "move_mhz", "status"]);
    if has_plan
        T.planned_freq_mhz = double(R.planned_freq_mhz);
        T.planned_forbidden = plan_forb;
    end
    parts{k} = T;
end
C = vertcat(parts{:});
end
