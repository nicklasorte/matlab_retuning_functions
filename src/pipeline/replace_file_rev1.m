function replace_file_rev1(app, src, file)
%replace_file_rev1  Put src in place of file, or leave file as it was.
%
%   replace_file_rev1(app, src, file) copies src beside file under a
%   temporary name, checks its size, and renames it. A rename inside one
%   folder doesn't write data, so a full disk or a lost server share stops
%   the copy, not the old file. src stays.
%
%   Errors: retune:workbook.
%
%   Built-ins: copyfile and movefile (movefile alone copies over the old
%   file when src is on another drive).
arguments
    app %#ok<INUSA> headless-first signature
    src (1, 1) string {mustBeFile}
    file (1, 1) string
end
part = fullfile(fileparts(file), "part_" + string(java.util.UUID.randomUUID) + ".tmp");
c = onCleanup(@() delete_if_there(part));
[ok, msg] = copyfile(src, part);          % no force: it would write into a read-only folder
if ok && dir(part).bytes ~= dir(src).bytes
    ok = false; msg = "the copy is incomplete";
end
if ok, [ok, msg] = movefile(part, file, "f"); end
if ~ok
    error("retune:workbook", "Can't write %s (open in Excel, or no room?): %s", file, msg);
end
end

function delete_if_there(f)
if isfile(f), delete(f); end
end
