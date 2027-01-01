function must_be_separation_table_rev1(T, column)
%must_be_separation_table_rev1  Output check: a table whose MHz column holds only numbers at least 0.
%
%   must_be_separation_table_rev1(T, column) stops unless T is a table that
%   has the named column, and every value there is a real, finite number at
%   least 0 (MHz). An empty table with the column passes. The functions that
%   build step 3's separations and frequencies use it in their arguments
%   (Output) block: a missing separation would otherwise read as 0 MHz or
%   drop the pair.
%
%   Errors: retune:separationTable.
%
%   Built-ins: isfinite. mustBeNonnegative and mustBeFinite considered, but
%   they can't name the column or the first bad row.
arguments
    T
    column (1, 1) string
end
if ~istable(T)
    error("retune:separationTable", "Expected a table, got %s.", class(T));
end
if ~ismember(column, string(T.Properties.VariableNames))
    error("retune:separationTable", "The table has no column %s.", column);
end
v = T.(column);
if ~isnumeric(v) || ~isreal(v)
    error("retune:separationTable", "Column %s must hold real numbers, got %s.", column, class(v));
end
bad = find(~(isfinite(v) & v >= 0), 1);
if ~isempty(bad)
    error("retune:separationTable", "Column %s must be a finite number at least 0 MHz; row %d is %g.", column, bad, v(bad));
end
end
