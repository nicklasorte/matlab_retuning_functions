function g = listed_radar_pairs_rev1(app, pairs, ids, radar, err_id)
%listed_radar_pairs_rev1  Radar numbers of pairs named by record.
%
%   g = listed_radar_pairs_rev1(app, pairs, ids, radar, err_id) returns the
%   two radar numbers of each row of pairs (n-by-2 record ids; any record
%   of a radar names it). ids and radar: every record and its radar's
%   number. A pair with neither record in ids is skipped (a run of part of
%   the country).
%
%   Errors (err_id): one record of a pair isn't in ids, or both are of one
%   radar.
%
%   Built-ins: ismember.
arguments
    app %#ok<INUSA> headless-first signature
    pairs (:, 2) string
    ids (:, 1) string
    radar (:, 1) double
    err_id (1, 1) string
end
[in, k] = ismember(pairs, ids);
half = in(:, 1) ~= in(:, 2);
if any(half)
    error(err_id, "Pair %s: only one record is in this run.", strjoin(pairs(find(half, 1), :), "|"));
end
use = all(in, 2);
g = reshape(radar(k(use, :)), [], 2);
same = find(g(:, 1) == g(:, 2), 1);
if ~isempty(same)
    p = pairs(use, :);
    error(err_id, "Pair %s: both records are of one radar.", strjoin(p(same, :), "|"));
end
end
