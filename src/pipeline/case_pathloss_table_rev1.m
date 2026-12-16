function t = case_pathloss_table_rev1(app, pl_all, rel_pct)
%case_pathloss_table_rev1  One link budget case's pair table from the all-cases path loss table.
%
%   t = case_pathloss_table_rev1(app, pl_all, rel_pct) takes the path loss
%   stage's table for every case (one pathloss_db_r<value> column per ITM
%   reliability; rel_column_names_rev1) and returns the table for the case
%   at rel_pct percent:
%     1. undoes the screen-miss promotions of the run's own reliability
%        (within_se back to 0 where screen_promoted, screen_promoted false);
%     2. sets pathloss_db to the case's column and drops the reliability
%        columns;
%     3. promotes screen misses again with the case's path loss
%        (promote_screen_misses_rev1, matlab_retuning_linkbudget).
%   So a case at a reliability with less loss than the run's keeps the
%   dropped pairs that a separate run at that reliability would add (red
%   team RT-01, December 16, 2026). A table with one reliability (no
%   reliability columns) comes back unchanged.
%
%   Errors: retune:linkBudgetCases (no column for rel_pct).
%
%   Built-ins: startsWith, removevars; promotion reuses
%   promote_screen_misses_rev1.

arguments
    app
    pl_all table
    rel_pct (1, 1) double
end
t = pl_all;
vars = string(t.Properties.VariableNames);
rel_names = vars(startsWith(vars, "pathloss_db_r"));
if isempty(rel_names)
    return
end
col = rel_column_names_rev1(rel_pct);
if ~ismember(col, rel_names)
    error("retune:linkBudgetCases", "No path loss column %s (columns: %s).", col, strjoin(rel_names, ", "));
end
if ismember("screen_promoted", vars)
    p = logical(t.screen_promoted);
    t.within_se(p) = 0;
    t.screen_promoted(:) = false;
end
t.pathloss_db = t.(col);
t = removevars(t, rel_names);
t = promote_screen_misses_rev1(app, t);
end
