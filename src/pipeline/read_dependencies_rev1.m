function D = read_dependencies_rev1(app, file)
%read_dependencies_rev1  Read the dependency list (or a pin snapshot) whole, every column as text.
%
%   D = read_dependencies_rev1(app, file) reads a CSV like
%   config/pipeline_dependencies_rev1.csv with the header on line 1 and every
%   column as string. readtable's guesses break on a commit like
%   "08081e4": it reads as 8.081e7, and the header guess then skipped
%   rows. The same fix as read_ga_settings_rev1.
%
%   Built-ins: detectImportOptions, setvartype, readtable.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    file (1, 1) string
end

opts = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve");
opts.VariableNamesLine = 1;
opts.DataLines = [2 Inf];
opts = setvartype(opts, "string");
D = readtable(file, opts);
end
