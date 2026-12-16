function names = rel_column_names_rev1(rels)
%rel_column_names_rev1  Path loss column names for ITM reliabilities.
%
%   names = rel_column_names_rev1(rels) returns "pathloss_db_r<value>" for
%   each reliability in percent, with "." written as "_" (20 ->
%   pathloss_db_r20, 0.5 -> pathloss_db_r0_5). The stage that writes the
%   columns and the stage that reads them both use this function, so the
%   names always match.
%
%   Errors: retune:linkBudgetCases when a value doesn't read back exactly
%   from its name (more than 10 significant digits, for example
%   99.999999999), when two values give the same name, or when a name isn't
%   a valid variable name (for example 1e-05) (red team RT-05).
%
%   Built-ins: compose, str2double, isvarname.

arguments
    rels (1, :) double
end
txt = compose("%.10g", rels);
names = "pathloss_db_r" + replace(txt, ".", "_");
back = str2double(txt);
if any(back ~= rels)
    error("retune:linkBudgetCases", "ITM reliability %s doesn't fit a column name exactly; use at most 10 significant digits.", ...
        strjoin(compose("%.17g", rels(back ~= rels)), ", "));
end
ok = arrayfun(@isvarname, names);    % built-ins considered: matlab.lang.makeValidName (would rename silently)
if ~all(ok)
    error("retune:linkBudgetCases", "ITM reliability %s gives a column name that isn't valid (%s).", ...
        strjoin(txt(~ok), ", "), strjoin(names(~ok), ", "));
end
if numel(unique(names)) ~= numel(names)
    error("retune:linkBudgetCases", "Two ITM reliabilities give the same column name: %s.", strjoin(names, ", "));
end
end
