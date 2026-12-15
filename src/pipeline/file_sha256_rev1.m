function h = file_sha256_rev1(app, files, opts)
%file_sha256_rev1  SHA-256 of each file's bytes (64 hex characters each).
%
%   h = file_sha256_rev1(app, files) reads each file as bytes and returns
%   its hash, so a stage can tell whether an input changed.
%
%   h = file_sha256_rev1(app, files, normalize_eol=true) hashes text files
%   (.csv, .txt, .m) with each CR LF read as LF, so the same table written
%   by MATLAB on Windows (CR LF) and on a Mac or Linux (LF) hashes the same
%   and a stage workbook made on one machine matches on another. Other
%   files, such as .xlsx, are hashed as they are.
%
%   Errors: retune:pipeline (a file that doesn't exist).
%
%   Built-ins: fread, java.security.MessageDigest (no MATLAB built-in
%   hashes bytes).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    files (:, 1) string
    opts.normalize_eol (1, 1) logical = false
end

h = strings(numel(files), 1);
for k = 1:numel(files)    % one file at a time; built-ins considered: none hashes a file
    if ~isfile(files(k))
        error("retune:pipeline", "Input file not found: %s", files(k));
    end
    fid = fopen(files(k), "r");
    bytes = fread(fid, Inf, "*uint8");
    fclose(fid);
    if opts.normalize_eol && endsWith(lower(files(k)), [".csv", ".txt", ".m"]) && numel(bytes) > 1
        cr = [bytes(1:end-1) == 13 & bytes(2:end) == 10; false];
        bytes(cr) = [];
    end
    md = java.security.MessageDigest.getInstance("SHA-256");
    if ~isempty(bytes)
        md.update(bytes);
    end
    d = typecast(md.digest(), "uint8");
    h(k) = lower(string(reshape(dec2hex(d, 2)', 1, [])));
end
end
