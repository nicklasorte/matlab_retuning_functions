function h = retune_code_hash_rev1(app, code_root)
%retune_code_hash_rev1  One hash of all the pipeline's own code.
%
%   h = retune_code_hash_rev1(app, code_root) hashes every .m file under
%   code_root/src (pipeline and optimize: each file's path relative to
%   code_root and its SHA-256 with line endings ignored, sorted by path).
%   Every stage hash includes it (retune_stage_hash_rev1), so a change to
%   any function a stage calls, not only the stage's own wrapper, reruns
%   the stage (red team RT-07, December 15, 2026: a fix to the plan writer
%   had left an old plan in place). Dependency repos are covered by their
%   pinned commits.
%
%   Built-ins: dir with "**" (recursive), sort, file_sha256_rev1,
%   java.security.MessageDigest (no MATLAB built-in hashes text).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    code_root (1, 1) string
end

d = dir(fullfile(code_root, "src", "**", "*.m"));
files = string(fullfile({d.folder}, {d.name}))';
rel = replace(erase(files, code_root + filesep), "\", "/");
[rel, k] = sort(rel);
sha = file_sha256_rev1([], files(k), normalize_eol=true);
h = text_sha256(strjoin(rel + ":" + sha, newline));
end

function h = text_sha256(t)
md = java.security.MessageDigest.getInstance("SHA-256");
md.update(unicode2native(char(t), "UTF-8"));
d = typecast(md.digest(), "uint8");
h = lower(string(reshape(dec2hex(d, 2)', 1, [])));
end
