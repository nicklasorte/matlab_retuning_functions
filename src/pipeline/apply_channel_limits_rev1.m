function R = apply_channel_limits_rev1(app, R, L, opts)
%APPLY_CHANNEL_LIMITS_REV1 Put per-record forbidden channels on step 3 records.
%   R = APPLY_CHANNEL_LIMITS_REV1(app, R, L, Name=Value) adds forbid_mhz
%   ("lo-hi;lo-hi", inclusive MHz; "" for none) to the CP-SAT records R
%   (cpsat_assign_rev1) from the limits L (read_channel_limits_rev1), and:
%     - a record whose current frequency is forbidden must move
%       (must_move = 1). A record that doesn't move (step 0) and is a
%       NEXRAD record (opts.nexrad) becomes a mover in opts.mover_step with
%       the candidate band opts.band_mhz, because a record that stays keeps
%       a forbidden frequency;
%     - a mover whose whole candidate range is forbidden gets its lower
%       edge lowered to opts.floor_mhz (decision DM10) and limit_floor_used
%       = true;
%     - a mover with no channel left even then stops the run.
%
%   Name-value options:
%     nexrad      logical, one per record: records that may be promoted
%     mover_step  step for promoted records
%     floor_mhz   lower edge used when a hole covers the candidate range
%     band_mhz    [lo hi] candidate band for promoted records (default: the
%                 record's own cand_lo_mhz, cand_hi_mhz)
%
%   Errors: retune:limits (a limit names a record that isn't in R; a
%   forbidden current frequency on a record that can't move; no channel
%   left).
%   Built-ins: ismember, splitapply over findgroups for the text ranges.
arguments
    app %#ok<INUSA> headless-first signature
    R table
    L table
    opts.nexrad (:, 1) logical
    opts.mover_step (1, 1) double {mustBeInteger, mustBePositive}
    opts.floor_mhz (1, 1) double {mustBeFinite}
    opts.band_mhz (1, :) double = []
end
n = height(R);
id = string(R.record_id);
if numel(opts.nexrad) ~= n
    error("retune:limits", "nexrad needs one value per record (%d).", n);
end
if ~ismember("must_move", string(R.Properties.VariableNames)), R.must_move = zeros(n, 1); end
R.forbid_mhz = strings(n, 1);
R.limit_floor_used = false(n, 1);
if height(L) == 0, return; end
lid = string(L.record_id);
unknown = unique(lid(~ismember(lid, id)));
if ~isempty(unknown)
    error("retune:limits", "Limits name records that aren't in this problem: %s.", strjoin(unknown, ", "));
end
for k = find(ismember(id, lid))'
    rows = lid == id(k);
    lo = L.forbid_lo_mhz(rows); hi = L.forbid_hi_mhz(rows);
    R.forbid_mhz(k) = strjoin(compose("%d-%d", ceil(lo - 1e-9), floor(hi + 1e-9)), ";");
    cur = R.current_freq_mhz(k);
    cur_bad = any(cur >= lo & cur <= hi);
    if cur_bad && R.step(k) == 0
        if ~opts.nexrad(k)
            error("retune:limits", "Record %s sits on a forbidden channel (%g MHz) and can't move.", id(k), cur);
        end
        R.step(k) = opts.mover_step;
        if ~isempty(opts.band_mhz)
            R.cand_lo_mhz(k) = opts.band_mhz(1); R.cand_hi_mhz(k) = opts.band_mhz(2);
        end
        for v = intersect(["bonus_at_or_above_mhz", "penalty_below_mhz"], string(R.Properties.VariableNames))
            R.(v)(k) = NaN;
        end
        for v = intersect(["w_bonus", "w_penalty"], string(R.Properties.VariableNames))
            R.(v)(k) = 0;
        end
    end
    if cur_bad
        R.must_move(k) = 1;
    end
    if R.step(k) > 0
        ch = R.cand_lo_mhz(k):R.cand_hi_mhz(k);
        if ~any(free(ch, lo, hi))
            R.cand_lo_mhz(k) = min(R.cand_lo_mhz(k), opts.floor_mhz);
            R.limit_floor_used(k) = true;
            ch = R.cand_lo_mhz(k):R.cand_hi_mhz(k);
            if ~any(free(ch, lo, hi))
                error("retune:limits", "Record %s has no channel left in %g-%g MHz after its limits.", ...
                    id(k), R.cand_lo_mhz(k), R.cand_hi_mhz(k));
            end
        end
    end
end
end

function ok = free(ch, lo, hi)
% Channels outside every forbidden range. Built-ins: implicit expansion.
ok = ~any(ch(:) >= lo(:)' & ch(:) <= hi(:)', 2);
end
