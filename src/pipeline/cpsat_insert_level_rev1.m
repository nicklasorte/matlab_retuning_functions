function R = cpsat_insert_level_rev1(app, R, level)
%cpsat_insert_level_rev1  Make room for a new goal level among the records' goal levels.
%
%   R = cpsat_insert_level_rev1(app, R, level) renames every goal level
%   column L<k>_<name> of the records R (cpsat_assign_rev1) with k at or
%   above level to L<k+1>_<name>, so the caller can give level to another
%   goal, for example soft rows. The lower levels, the values and the other
%   columns don't change.
%
%   Built-ins: regexp (renamevars considered; it needs the changed names listed).
arguments
    app %#ok<INUSA> headless-first signature
    R table
    level (1, 1) double {mustBeInteger, mustBeGreaterThanOrEqual(level, 3)}
end
v = string(R.Properties.VariableNames);
t = regexp(v, '^L(\d+)_(.+)$', 'tokens', 'once');
new = v;
for q = find(~cellfun(@isempty, t))
    k = str2double(t{q}(1));
    if k >= level
        new(q) = "L" + (k + 1) + "_" + t{q}(2);
    end
end
R.Properties.VariableNames = new;    % all at once: renamevars one by one would meet a name still in use
end
