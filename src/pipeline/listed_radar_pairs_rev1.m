function g = listed_radar_pairs_rev1(app, pairs, ids, radar, err_id)
%listed_radar_pairs_rev1  Radar numbers of pairs named by record.
%
%   g = listed_radar_pairs_rev1(app, pairs, ids, radar, err_id) returns the
%   two radar numbers of each row of pairs (n-by-2 record ids; any record
%   of a radar names it). ids and radar: every record and its radar's
%   number.
%
%   Errors (err_id): a record isn't in ids (listed_pairs_in_run_rev1 drops the
%   pairs a run doesn't hold), or both are of one radar.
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
miss = find(~all(in, 2), 1);
if ~isempty(miss)
    error(err_id, "Pair %s: a record isn't in this run.", strjoin(pairs(miss, :), "|"));
end
g = reshape(radar(k), [], 2);
same = find(g(:, 1) == g(:, 2), 1);
if ~isempty(same)
    error(err_id, "Pair %s: both records are of one radar.", strjoin(pairs(same, :), "|"));
end
end
