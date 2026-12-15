function [tf, lookup] = stage_workbook_restore_rev1(app, workbook, manifest, input_hash, work)
%stage_workbook_restore_rev1  Unpack a stage workbook instead of running the stage.
%
%   tf = stage_workbook_restore_rev1(app, workbook, manifest, input_hash,
%   work) restores a stage from its workbook (stage_workbook_write_rev1)
%   when the workbook was made with the same inputs: the same input_hash,
%   the hash of the stage's input files (line endings ignored), settings,
%   and code. Then it writes each file back to its path under the work
%   folder, checks each against the hash recorded in the workbook, and
%   records the stage as done (stage_record_rev1). tf is false, and
%   nothing is written, when there is no workbook or it was made with
%   other inputs.
%
%   Every file is first written under a temporary name and checked; only
%   when all match are they moved into place.
%
%   A workbook of lookup files (stage_workbook_write_rev1 with only=...)
%   holds the least data the stage needs, not its outputs: the files are
%   restored, lookup lists their full paths, and the stage isn't recorded
%   as done, so the caller runs the stage with them (for path loss: the
%   ITM values per pair instead of a terrain run). lookup is empty for an
%   outputs workbook.
%
%   Errors: retune:stageWorkbook (no files sheet, a restored file that
%   doesn't match its recorded hash).
%
%   Built-ins: sheetnames, detectImportOptions, readtable, writetable,
%   java.nio.file.Files.move.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    workbook (1, 1) string
    manifest (1, 1) string
    input_hash (1, 1) string
    work (1, 1) string
end

tf = false;
lookup = strings(0, 1);
if ~isfile(workbook)
    return
end
F = read_sheet(workbook, "files");
if height(F) == 0 || any(F.input_hash ~= input_hash)
    return
end
n = height(F);
dest = fullfile(work, F.file);
tmp = write_temp_files(workbook, F, dest);
got = file_sha256_rev1([], tmp, normalize_eol=true);
bad = got ~= F.sha256;
if any(bad)
    delete_all(tmp);
    error("retune:stageWorkbook", "%s: restored files don't match their recorded hash: %s", workbook, strjoin(F.file(bad), ", "));
end
for k = 1:n
    move_replace(tmp(k), dest(k));
end
tf = true;
if all(F.role == "lookup")
    lookup = dest;
    return
end
stage_record_rev1([], manifest, input_hash, F.file(F.role == "output"));
end

function tmp = write_temp_files(workbook, F, dest)
% Each file under a temporary name beside its destination.
n = height(F);
tmp = strings(n, 1);
try
    for k = 1:n    % one file at a time; built-ins considered: unpack_workbook_rev1 writes one sheet per file
    d = fileparts(dest(k));
    if ~isfolder(d)
        mkdir(d);
    end
    [~, ~, ext] = fileparts(dest(k));
    tmp(k) = string(tempname(d)) + ext;
    names = split(F.sheets(k), ";");
    if F.kind(k) == "csv"
        parts = cell(numel(names), 1);
        for p = 1:numel(names)
            parts{p} = read_sheet(workbook, names(p));
        end
        writetable(vertcat(parts{:}), tmp(k));
    else
        T = read_sheet(workbook, names(1));
        txt = strjoin(T.text, "");
        fid = fopen(tmp(k), "w");
        fwrite(fid, unicode2native(char(txt), "UTF-8"));
        fclose(fid);
    end
    end
catch err
    delete_all(tmp);                           % no half-restored files left behind
    rethrow(err);
end
end

function T = read_sheet(workbook, sheet)
% A sheet with every column as text (as unpack_workbook_rev1).
if ~any(string(sheetnames(workbook)) == sheet)
    error("retune:stageWorkbook", "%s has no sheet %s.", workbook, sheet);
end
o = detectImportOptions(workbook, Sheet=sheet, VariableNamingRule="preserve");
o.VariableNamesRange = "A1";
o.DataRange = "A2";
o = setvartype(o, "string");
T = readtable(workbook, o);
if any(T.Properties.VariableNames == "text")
    T.text(ismissing(T.text)) = "";
end
end

function delete_all(files)
for k = 1:numel(files)
    if files(k) ~= "" && isfile(files(k))
        delete(files(k));
    end
end
end

function move_replace(src, dst)
% Rename src to dst, replacing dst (java.nio.file.Files.move; movefile deletes and copies).
opt = javaArray("java.nio.file.CopyOption", 1);
opt(1) = java.nio.file.StandardCopyOption.REPLACE_EXISTING;
java.nio.file.Files.move(java.io.File(src).toPath(), java.io.File(dst).toPath(), opt);
end
