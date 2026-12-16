function names = stale_case_folders_rev1(case_dir, case_ids)
%stale_case_folders_rev1  Case folders that no current case owns.
%
%   names = stale_case_folders_rev1(case_dir, case_ids) returns the names
%   of the folders in case_dir that match no case id (ignoring letter
%   case, as read_link_budget_cases_rev1 does), as a column of strings.
%   Files are skipped. Stage 2g warns about them so results from removed
%   cases aren't read as current (red team RT-09, December 16, 2026).
%
%   Built-ins: dir, setdiff, lower.
arguments
    case_dir (1, 1) string
    case_ids (:, 1) string
end
d = dir(case_dir);
d = d([d.isdir] & ~ismember({d.name}, {'.', '..'}));
names = string({d.name})';
names = names(~ismember(lower(names), lower(case_ids)));
names = reshape(names, [], 1);
if isempty(names)
    names = strings(0, 1);
end
end
