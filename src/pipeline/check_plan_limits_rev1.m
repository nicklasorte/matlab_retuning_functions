function V = check_plan_limits_rev1(app, P, L)
%CHECK_PLAN_LIMITS_REV1 Final frequencies that fall in a forbidden range.
%   V = CHECK_PLAN_LIMITS_REV1(app, P, L) returns one row per record of
%   P (radar_id, final_freq_mhz: the new frequency of a moved record, the
%   current frequency of one that stays; NaN for a released record) whose
%   final frequency is in a range of L (read_channel_limits_rev1): radar_id,
%   final_freq_mhz, forbid_lo_mhz, forbid_hi_mhz. Empty when every record
%   is clear. Its own code, not the solver's, so it checks the solve.
%   Built-ins: ismember, implicit expansion.
arguments
    app %#ok<INUSA> headless-first signature
    P table
    L table
end
V = table(strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), ...
    VariableNames=["radar_id", "final_freq_mhz", "forbid_lo_mhz", "forbid_hi_mhz"]);
if height(L) == 0, return; end
[ok, k] = ismember(string(L.record_id), string(P.radar_id));
f = NaN(height(L), 1);
f(ok) = P.final_freq_mhz(k(ok));
hit = ok & f >= L.forbid_lo_mhz & f <= L.forbid_hi_mhz;
V = table(string(L.record_id(hit)), f(hit), L.forbid_lo_mhz(hit), L.forbid_hi_mhz(hit), ...
    VariableNames=["radar_id", "final_freq_mhz", "forbid_lo_mhz", "forbid_hi_mhz"]);
end
