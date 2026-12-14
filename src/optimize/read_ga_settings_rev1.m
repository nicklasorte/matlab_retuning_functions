function T = read_ga_settings_rev1(app, file)
%read_ga_settings_rev1  Read a GA settings CSV (setting, value, unit, source, verify_flag).
%
%   T = read_ga_settings_rev1(app, file) reads a settings CSV
%   with the header fixed to line 1 and data from line 2, every column as
%   text. readtable's header detection dropped the first row when its
%   value was text and the others numbers.
%
%   Errors: retune:gaSettings (missing file, missing setting or value
%   column, a setting listed twice).
%
%   Built-ins: detectImportOptions, setvartype, readtable.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    file (1, 1) string
end

if ~isfile(file)
    error("retune:gaSettings", "Settings file not found: %s", file);
end
opts = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve");
opts.VariableNamesLine = 1;
opts.DataLines = [2 Inf];
opts = setvartype(opts, "string");
T = readtable(file, opts);
if ~all(ismember(["setting", "value"], string(T.Properties.VariableNames)))
    error("retune:gaSettings", "%s needs setting and value columns.", file);
end
if numel(unique(T.setting)) ~= height(T)
    error("retune:gaSettings", "%s lists a setting more than once.", file);
end
end
