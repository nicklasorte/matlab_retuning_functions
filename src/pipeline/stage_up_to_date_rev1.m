function tf = stage_up_to_date_rev1(app, manifest, input_hash)
%stage_up_to_date_rev1  True when a stage already ran with these inputs and its outputs are all there.
%
%   tf = stage_up_to_date_rev1(app, manifest, input_hash) reads the
%   manifest CSV that stage_record_rev1 wrote. The stage can be skipped
%   only if it recorded the same input hash and every output file it
%   listed still exists.
%
%   Built-ins: readtable, isfile.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    manifest (1, 1) string
    input_hash (1, 1) string
end

tf = false;
if ~isfile(manifest)
    return
end
opts = detectImportOptions(manifest, Delimiter=",", VariableNamingRule="preserve");
opts.VariableNamesLine = 1;
opts.DataLines = [2 Inf];
opts = setvartype(opts, "string");
M = readtable(manifest, opts);
if height(M) == 0 || any(M.input_hash ~= input_hash)
    return
end
tf = all(isfile(M.output));
end
