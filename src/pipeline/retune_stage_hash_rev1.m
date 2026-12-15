function h = retune_stage_hash_rev1(app, work, files, settings, code_hash)
%retune_stage_hash_rev1  Fingerprint of a pipeline stage: input files, settings, and code.
%
%   h = retune_stage_hash_rev1(app, work, files, settings, code_hash)
%   hashes the stage's input files (SHA-256, line endings ignored), its
%   settings (a struct), and code_hash: retune_code_hash_rev1 of all the
%   pipeline's code when running from source, or the build's commits in
%   the compiled app. A stage reruns when any of them changes (red team
%   RT-07, December 15, 2026).
%
%   So that a stage workbook made on one machine matches on another:
%     - cache_dir is left out: it says where results are kept, not what
%       they are;
%     - text settings are made relative to the work folder, with "/" as the
%       separator;
%     - CR LF and LF line endings hash the same.
%
%   Built-ins: rmfield, erase, replace, jsonencode, file_sha256_rev1,
%   java.security.MessageDigest (no MATLAB built-in hashes text).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    work (1, 1) string
    files (:, 1) string
    settings (1, 1) struct
    code_hash (1, :) string
end

if isfield(settings, "cache_dir")
    settings = rmfield(settings, "cache_dir");
end
names = fieldnames(settings);
for k = 1:numel(names)    % one setting at a time; built-ins considered: structfun can't keep non-text fields as they are
    v = settings.(names{k});
    if isstring(v) || ischar(v)
        settings.(names{k}) = replace(erase(string(v), work + filesep), "\", "/");
    end
end
sha = file_sha256_rev1([], files, normalize_eol=true);
txt = jsonencode(struct(files=sha, settings=settings, code=code_hash));
md = java.security.MessageDigest.getInstance("SHA-256");
md.update(unicode2native(txt, "UTF-8"));
d = typecast(md.digest(), "uint8");
h = lower(string(reshape(dec2hex(d, 2)', 1, [])));
end
