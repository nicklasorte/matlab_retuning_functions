function t = stamp_case_screen_hash_rev1(app, t, base_hash, case_hash)
%stamp_case_screen_hash_rev1  Replace the base screen hash with a case's, after checking it.
%
%   t = stamp_case_screen_hash_rev1(app, t, base_hash, case_hash) sets
%   every t.screen_hash to case_hash. It first checks that every row
%   carries base_hash, the hash of the base configuration that the path
%   loss stage stamped, so a table from another configuration or radar
%   list stops the run instead of passing the link budget stage's check
%   (red team RT-06, December 16, 2026).
%
%   Errors: retune:screenHash (no screen_hash column, or a row whose hash
%   isn't base_hash).
%
%   Built-ins: all, repmat.
arguments
    app %#ok<INUSA> headless-first signature
    t table
    base_hash (1, 1) string
    case_hash (1, 1) string
end
if ~ismember("screen_hash", t.Properties.VariableNames)
    error("retune:screenHash", "The path loss table has no screen_hash column.");
end
h = string(t.screen_hash);
bad = h ~= base_hash;
if any(bad)
    error("retune:screenHash", "%d of %d path loss rows carry screen hash %s, not the base configuration's %s; rerun stage 2g's path loss.", ...
        nnz(bad), height(t), h(find(bad, 1)), base_hash);
end
t.screen_hash = repmat(case_hash, height(t), 1);
end
