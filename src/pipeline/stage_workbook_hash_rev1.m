function h = stage_workbook_hash_rev1(app, workbook)
%stage_workbook_hash_rev1  Input hash a stage workbook was made with ("" if none).
%
%   h = stage_workbook_hash_rev1(app, workbook) reads the files sheet of a
%   stage workbook (stage_workbook_write_rev1). The pipeline uses it to
%   tell whether a workbook is current or needs rewriting.
%
%   Built-ins: sheetnames, readtable.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    workbook (1, 1) string
end

h = "";
if ~isfile(workbook) || ~any(string(sheetnames(workbook)) == "files")
    return
end
o = detectImportOptions(workbook, Sheet="files", VariableNamingRule="preserve");
o = setvartype(o, "string");
F = readtable(workbook, o);
if height(F) > 0 && any(string(F.Properties.VariableNames) == "input_hash")
    h = F.input_hash(1);
end
end
