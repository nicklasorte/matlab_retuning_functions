function g = workbook_group_names_rev1(app, gmf, rules)
%workbook_group_names_rev1  Group name of each step 1 record.
%
%   g = workbook_group_names_rev1(app, gmf, rules) applies the rules, n x 2
%   string: "family/agency" ("*" for any agency) and the group name. The
%   first rule that matches wins.
%
%   Errors: retune:workbook (a rule that isn't family/agency, a record no
%   rule matches).
%
%   Built-ins: split, string comparison.
arguments
    app %#ok<INUSA> headless-first signature
    gmf table
    rules (:, 2) string
end
g = strings(height(gmf), 1);
f = string(gmf.family);
a = string(gmf.agency);
for k = size(rules, 1):-1:1     % last to first, so the first match wins
    r = split(rules(k, 1), "/");
    if numel(r) ~= 2
        error("retune:workbook", "A group rule must be family/agency (got %s).", rules(k, 1));
    end
    g(f == r(1) & (a == r(2) | r(2) == "*")) = rules(k, 2);
end
if any(g == "")
    k = find(g == "", 1);
    error("retune:workbook", "%d records match no group rule (first: %s/%s).", nnz(g == ""), f(k), a(k));
end
end
