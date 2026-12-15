function keep = prefer_optional_rev1(app, candidates, optional_ids)
%prefer_optional_rev1  Which radars to keep in place: optional movers first.
%
%   keep = prefer_optional_rev1(app, candidates, optional_ids) returns the
%   candidates that are optional movers (in optional_ids) when there are
%   any, otherwise all candidates. An optional mover is one that only
%   leaves its band if it can, such as a radar in 2800-2810 MHz today; a
%   core mover has to leave 2700-2800 MHz. Keeping an optional mover in
%   place before a core one means clearing 2800-2810 MHz never costs a
%   radar its way out of 2700-2800 MHz (Nick, December 15, 2026: do this
%   only if we found the others a home out of 2700-2800 MHz).
%
%   Built-ins: ismember.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    candidates (:, 1) string
    optional_ids (:, 1) string
end

opt = ismember(candidates, optional_ids);
if any(opt)
    keep = candidates(opt);
else
    keep = candidates;
end
end
