function t = cpsat_unsolved_levels_rev1(app, R, soft, levels)
%cpsat_unsolved_levels_rev1  Goal levels a CP-SAT solve was given but didn't solve.
%
%   t = cpsat_unsolved_levels_rev1(app, R, soft, levels) returns one line
%   of text per goal level that has a weight on a mover of the records R
%   (columns L<k>_*, cpsat_assign_rev1) or a soft row with a mover (soft:
%   a, b, level; may be empty) and that has no plan in levels (the solve's
%   levels struct: level, status). When a level stops at its time limit
%   without a plan, the solver keeps the plan of the level above and skips
%   every later level, so those goals had no say in the plan. t is empty
%   when every level was solved.
%
%   Built-ins: regexp, setdiff, ismember.
arguments
    app %#ok<INUSA> headless-first signature
    R table
    soft table
    levels struct
end
mv = R.step > 0;
v = string(R.Properties.VariableNames);
k_all = zeros(1, 0); name = strings(1, 0);
for q = find(~cellfun(@isempty, regexp(v, '^L\d+_w_', 'once')))
    w = str2double(string(R.(v(q))));
    if ~any(w(mv) ~= 0 & ~isnan(w(mv))), continue, end
    k = str2double(extractBetween(v(q), "L", "_w_"));
    kind = extractAfter(v(q), "_w_");
    switch kind
        case "cross", n = "switch rules across agencies";
        case "waves", n = "switch waves";
        case "first", n = "groups that switch first";
        otherwise
            x = string(R.("L" + k + "_" + kind + "_mhz"));
            x = unique(x(mv & x ~= "" & ~ismissing(x)));
            n = "records " + replace(kind, "short", "below") + " ";
            if isscalar(x), n = n + x + " MHz"; else, n = n + "their own limits"; end
    end
    k_all(end + 1) = k; name(end + 1) = n; %#ok<AGROW> about 15 levels
end
if height(soft) > 0
    ids = string(R.record_id(mv));
    s = soft(ismember(string(soft.a), ids) | ismember(string(soft.b), ids), :);
    for k = unique(s.level)'
        k_all(end + 1) = k; name(end + 1) = "margin pairs"; %#ok<AGROW> at most three
    end
end
done = zeros(1, 0);
for e = levels(:)'
    if ismember(string(e.status), ["OPTIMAL", "FEASIBLE", "HELD"]), done(end + 1) = e.level; end %#ok<AGROW>
end
t = strings(0, 1);
for k = setdiff(k_all, done)
    t(end + 1, 1) = "level " + k + " (" + strjoin(unique(name(k_all == k)), ", ") + ")"; %#ok<AGROW>
end
end
