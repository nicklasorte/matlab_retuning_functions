function [in_run, skipped] = listed_pairs_in_run_rev1(app, pairs, all_ids, run_ids, err_id)
%listed_pairs_in_run_rev1  The listed pairs of records that a run holds.
%
%   [in_run, skipped] = listed_pairs_in_run_rev1(app, pairs, all_ids,
%   run_ids, err_id) checks every id of pairs (n-by-2) against all_ids (the
%   whole step 1 table) and splits the pairs: in_run have both records in
%   run_ids, skipped don't (a run of some states).
%
%   Errors (err_id): an id isn't in all_ids, so a mistyped id can't switch
%   a pair off unseen.
%
%   Built-ins: ismember.
arguments
    app %#ok<INUSA> headless-first signature
    pairs (:, 2) string
    all_ids (:, 1) string
    run_ids (:, 1) string
    err_id (1, 1) string
end
bad = pairs(~ismember(pairs, all_ids));
if ~isempty(bad)
    error(err_id, "Listed pair: record %s isn't in the step 1 table (check the spaces in the id).", strjoin("""" + bad(:) + """", ", "));
end
ok = all(ismember(pairs, run_ids), 2);
in_run = pairs(ok, :);
skipped = pairs(~ok, :);
end
