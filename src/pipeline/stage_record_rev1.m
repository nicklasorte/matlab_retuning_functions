function stage_record_rev1(app, manifest, input_hash, outputs)
%stage_record_rev1  Record that a stage finished: its input hash and output files.
%
%   stage_record_rev1(app, manifest, input_hash, outputs) writes the
%   manifest CSV (one row per output file) that stage_up_to_date_rev1
%   reads on the next run.
%
%   Built-ins: writetable, datetime.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    manifest (1, 1) string
    input_hash (1, 1) string
    outputs (:, 1) string
end

n = numel(outputs);
M = table(repmat(input_hash, n, 1), outputs, repmat(string(datetime("now", Format="yyyy-MM-dd HH:mm:ss")), n, 1), ...
    VariableNames=["input_hash", "output", "finished"]);
writetable(M, manifest);
end
