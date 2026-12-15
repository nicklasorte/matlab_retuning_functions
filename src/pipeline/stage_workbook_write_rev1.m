function stage_workbook_write_rev1(app, workbook, manifest, work, opts)
%stage_workbook_write_rev1  Save a pipeline stage's output files in one Excel workbook.
%
%   stage_workbook_write_rev1(app, workbook, manifest, work) reads the
%   stage record (stage_record_rev1: input_hash, output paths relative to
%   the work folder) and writes every output file to the workbook, so
%   someone with the Excel files can skip the stage
%   (stage_workbook_restore_rev1). Nick, December 15, 2026: a separate
%   Excel file for each large piece of data, for every stage.
%
%   Sheets:
%     files      one row per file: file (path relative to the work
%                folder), kind ("csv" or "text"), sheets (";"-joined),
%                sha256 (line endings ignored, file_sha256_rev1), role
%                ("output" or "extra"), input_hash
%     f<k>_<p>   file k, part p. A CSV is stored as a table with every
%                value as text, so 007 or 08081e4 stays as written; a CSV
%                longer than max_rows rows is split across sheets. A text
%                file is stored as its text in cells of up to 32,000
%                characters.
%
%   Name-value options:
%     extra     more files to carry (relative paths) that aren't stage
%               outputs, for example a summary .txt file
%     only      carry only these files (relative paths), as role "lookup",
%               in place of the stage outputs: the least data a run needs
%               to rebuild the outputs cheaply, for example the ITM path
%               loss and takeoff angles per pair (Nick, December 15, 2026:
%               "Just pathloss and take off angles and the necessary ids")
%     max_rows  data rows per sheet (1,000,000; Excel holds 1,048,576)
%
%   The workbook is written under a temporary name in the same folder and
%   then moved into place, so a reader never sees half a workbook.
%
%   Errors: retune:stageWorkbook (empty stage record, a missing file).
%
%   Built-ins: detectImportOptions, setvartype, readtable, writetable
%   (Sheet), java.nio.file.Files.move. pack_csvs_to_workbook_rev1 writes
%   one whole sheet per file; this splits long files and records hashes.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    workbook (1, 1) string
    manifest (1, 1) string
    work (1, 1) string
    opts.extra (:, 1) string = strings(0, 1)
    opts.max_rows (1, 1) double {mustBeInteger, mustBePositive} = 1e6
    opts.only (:, 1) string = strings(0, 1)
end

M = read_text_table(manifest);
if height(M) == 0
    error("retune:stageWorkbook", "Stage record %s lists no outputs.", manifest);
end
if isempty(opts.only)
    files = [M.output; opts.extra];
    role = [repmat("output", height(M), 1); repmat("extra", numel(opts.extra), 1)];
else
    files = opts.only;
    role = repmat("lookup", numel(files), 1);
end
n = numel(files);
abs_files = fullfile(work, files);
missing = ~isfile(abs_files);
if any(missing)
    error("retune:stageWorkbook", "Stage output not found: %s", strjoin(files(missing), ", "));
end
kind = repmat("text", n, 1);
kind(endsWith(lower(files), ".csv")) = "csv";
sheets = strings(n, 1);
sha = file_sha256_rev1([], abs_files, normalize_eol=true);

folder = fileparts(workbook);
tmp = string(tempname(folder)) + ".xlsx";
cleanup = onCleanup(@() delete_if(tmp));
for k = 1:n    % one file at a time; built-ins considered: writetable writes one sheet per call
    if kind(k) == "csv"
        T = read_text_table(abs_files(k));
        parts = max(1, ceil(height(T) / opts.max_rows));
        names = "f" + k + "_" + (1:parts)';
        for p = 1:parts
            rows = (p - 1) * opts.max_rows + 1:min(p * opts.max_rows, height(T));
            writetable(T(rows, :), tmp, Sheet=names(p));
        end
    else
        txt = string(fileread(abs_files(k)));
        txt = replace(txt, char([13 10]), newline);
        cut = 32000;                                         % Excel holds 32,767 characters a cell
        L = strlength(txt);
        starts = 1:cut:max(L, 1);
        chunks = strings(numel(starts), 1);
        for j = 1:numel(starts)
            chunks(j) = extractBetween(txt, starts(j), min(starts(j) + cut - 1, max(L, starts(j))));
        end
        if L == 0
            chunks = "";
        end
        names = "f" + k + "_1";
        writetable(table(chunks, VariableNames="text"), tmp, Sheet=names);
    end
    sheets(k) = strjoin(names, ";");
end
F = table(files, kind, sheets, sha, role, repmat(M.input_hash(1), n, 1), ...
    VariableNames=["file", "kind", "sheets", "sha256", "role", "input_hash"]);
writetable(F, tmp, Sheet="files");
move_replace(tmp, workbook);
end

function T = read_text_table(file)
% Every column as text, header on line 1 (as pack_csvs_to_workbook_rev1).
o = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
o = setvartype(o, "string");
T = readtable(file, o);
end

function delete_if(f)
if isfile(f)
    delete(f);
end
end

function move_replace(src, dst)
% Rename src to dst, replacing dst (java.nio.file.Files.move; movefile deletes and copies).
opt = javaArray("java.nio.file.CopyOption", 1);
opt(1) = java.nio.file.StandardCopyOption.REPLACE_EXISTING;
java.nio.file.Files.move(java.io.File(src).toPath(), java.io.File(dst).toPath(), opt);
end
