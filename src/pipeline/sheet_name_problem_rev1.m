function msg = sheet_name_problem_rev1(app, names)
%sheet_name_problem_rev1  Why Excel won't take these sheet names ("" when it will).
%
%   msg = sheet_name_problem_rev1(app, names) checks the names of every
%   sheet of one workbook: 1 to 31 characters, all different (letter case
%   ignored), none of \ / ? * [ ] :, no apostrophe at either end, and not
%   History, which Excel reserves.
%
%   Built-ins: strlength, contains, unique (matlab.lang.makeValidName is
%   for variables, not sheets).
arguments
    app %#ok<INUSA> headless-first signature
    names string
end
names = names(:);
msg = "";
bad = ismissing(names) | strlength(names) == 0 | strlength(names) > 31 | contains(names, ["\", "/", "?", "*", "[", "]", ":"]) | ...
    startsWith(names, "'") | endsWith(names, "'") | lower(names) == "history";
if any(bad)
    msg = "Excel doesn't take the sheet name """ + fillmissing(names(find(bad, 1)), "constant", "") + ...
        """ (1 to 31 characters, none of \ / ? * [ ] :, no apostrophe at either end, not History).";
elseif numel(unique(lower(names))) ~= numel(names)
    msg = "Sheet names must all be different, and ""Link budget"" is taken.";
end
end
