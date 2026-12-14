function pack_csvs_to_workbook_rev1(app, csv_files, sheets, workbook)
%pack_csvs_to_workbook_rev1  Write CSV files into one workbook, one sheet each, every value as text.
%
%   pack_csvs_to_workbook_rev1(app, csv_files, sheets, workbook) reads each
%   CSV with every column as text and writes it to its own sheet, so a
%   value such as 08081e4 or 007 stays exactly as written. An existing
%   workbook is replaced. unpack_workbook_rev1 reverses it.
%
%   Errors: retune:workbook (a missing file, a sheet name longer than 31
%   characters or listed twice, unequal list lengths).
%
%   Built-ins: detectImportOptions, setvartype, readtable, writetable
%   (Sheet). Every column is read as string so writetable stores text cells.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    csv_files (:, 1) string
    sheets (:, 1) string
    workbook (1, 1) string
end

if numel(csv_files) ~= numel(sheets)
    error("retune:workbook", "Give one sheet name per CSV file.");
end
if any(strlength(sheets) > 31) || any(strlength(sheets) == 0)
    error("retune:workbook", "Sheet names must have 1 to 31 characters.");
end
if numel(unique(sheets)) ~= numel(sheets)
    error("retune:workbook", "A sheet name is listed twice.");
end
if isfile(workbook)
    delete(workbook);
end
for k = 1:numel(csv_files)    % one sheet per file; built-ins considered: writetable writes one sheet per call
    if ~isfile(csv_files(k))
        error("retune:workbook", "CSV file not found: %s", csv_files(k));
    end
    o = detectImportOptions(csv_files(k), Delimiter=",", VariableNamingRule="preserve");
    o.VariableNamesLine = 1;
    o.DataLines = [2 Inf];
    o = setvartype(o, "string");
    T = readtable(csv_files(k), o);
    writetable(T, workbook, Sheet=sheets(k));
end
end
