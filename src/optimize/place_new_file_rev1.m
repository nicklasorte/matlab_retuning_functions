function place_new_file_rev1(tmp, f, opts)
%PLACE_NEW_FILE_REV1 Make a finished temporary file the final file, only if no file is there yet.
%   place_new_file_rev1(tmp, f) gives the finished file tmp the name f in
%   one step, so a reader never sees a partial f, and fails with
%   retune:placeFile if f already exists (the first writer wins). It
%   first tries a hard link. Drives that have no hard links (some Windows
%   and network drives answer "The parameter is incorrect") get a plain
%   rename instead, which also fails if f exists. The caller deletes tmp
%   if it's still there.
%
%   opts.link_fn: the hard-link call, @(f, tmp); tests replace it.
%
%   Built-ins considered: movefile (not atomic; replaces f), Files.move
%   with ATOMIC_MOVE (replaces f on Windows).
arguments
    tmp (1, 1) string
    f (1, 1) string
    opts.link_fn function_handle = @link
end
try
    opts.link_fn(f, tmp);
    return
catch link_err
    if isfile(f)
        error("retune:placeFile", "Placing %s failed: the file already exists.", f);
    end
end
try
    java.nio.file.Files.move(java.io.File(char(tmp)).toPath(), java.io.File(char(f)).toPath(), ...
        javaArray("java.nio.file.CopyOption", 0));
catch move_err
    error("retune:placeFile", "Placing %s failed (it may already exist). Hard link: %s Rename: %s", ...
        f, link_err.message, move_err.message);
end
end

function link(f, tmp)
java.nio.file.Files.createLink(java.io.File(char(f)).toPath(), java.io.File(char(tmp)).toPath());
end
