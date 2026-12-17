function [status, is_failure] = scenario_status_rev1(e, looser)
%scenario_status_rev1  A stopped scenario's status, and whether it is a failure.
%
%   [status, is_failure] = scenario_status_rev1(e, looser) reads the
%   error e from retune_step3_cpsat_rev1. Results (is_failure false):
%     "infeasible"                  the solver proved no plan exists
%     "infeasible (implied by X)"   nested in scenario X (looser), which
%                                   has no plan (retune:cpsatImpliedInfeasible)
%     "no plan in the time limit"   the solver found none in its time (UNKNOWN)
%   Anything else is a failure: "error: <identifier> <message>".
%
%   Built-ins: contains, startsWith.
arguments
    e (1, 1) MException
    looser (1, 1) string = ""
end
msg = string(e.message);
is_failure = false;
if e.identifier == "retune:cpsatImpliedInfeasible"
    status = "infeasible (implied by " + looser + ")";
elseif contains(msg, "no plan: INFEASIBLE")
    status = "infeasible";
elseif contains(msg, "no plan: UNKNOWN")
    status = "no plan in the time limit";
else
    status = "error: " + string(e.identifier) + " " + msg;
    is_failure = true;
end
end
