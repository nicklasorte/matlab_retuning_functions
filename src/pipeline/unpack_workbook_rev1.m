function files = unpack_workbook_rev1(app, workbook, out_folder, sheets, csv_names)
%unpack_workbook_rev1  Write sheets of a workbook to CSV files, every value as text.
%
%   files = unpack_workbook_rev1(app, workbook, out_folder, sheets,
%   csv_names) reads each named sheet with every column as text and writes
%   it to out_folder/csv_names(k). The same workbook always gives the same
%   bytes, so a stage's input hash only changes when a value changes.
%   pack_csvs_to_workbook_rev1 makes such a workbook.
%
%   Errors: retune:workbook (missing workbook or sheet, unequal lists).
%
%   Built-ins: sheetnames, detectImportOptions (Sheet), setvartype,
%   readtable, writetable.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    workbook (1, 1) string
    out_folder (1, 1) string
    sheets (:, 1) string
    csv_names (:, 1) string
end

if ~isfile(workbook)
    error("retune:workbook", "Workbook not found: %s", workbook);
end
if numel(sheets) ~= numel(csv_names)
    error("retune:workbook", "Give one CSV name per sheet.");
end
have = string(sheetnames(workbook));
missing = setdiff(sheets, have);
if ~isempty(missing)
    error("retune:workbook", "%s has no sheet named %s.", workbook, strjoin(missing, ", "));
end
if ~isfolder(out_folder)
    mkdir(out_folder);
end
files = fullfile(out_folder, csv_names);
for k = 1:numel(sheets)    % one file per sheet; built-ins considered: readtable reads one sheet per call
    o = detectImportOptions(workbook, Sheet=sheets(k), VariableNamingRule="preserve");
    o.VariableNamesRange = "A1";
    o.DataRange = "A2";
    o = setvartype(o, "string");
    T = readtable(workbook, o);
    writetable(T, files(k));
end
end
