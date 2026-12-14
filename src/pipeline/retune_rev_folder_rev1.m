function r = retune_rev_folder_rev1(rev_folder)
%retune_rev_folder_rev1  Read a rev folder: its rev number, its two Excel inputs, and where outputs and caches go.
%
%   r = retune_rev_folder_rev1(rev_folder) takes a folder named rev<N> (any
%   capitalization, for example Rev2) that holds gmf_rev<N>.xlsx (the GMF
%   pull) and inputs_rev<N>.xlsx (the inputs workbook). r has:
%     rev          N
%     gmf_xlsx     <rev_folder>/gmf_rev<N>.xlsx
%     inputs_xlsx  <rev_folder>/inputs_rev<N>.xlsx
%     rev_dir      the rev folder; the outputs go here
%     work_root    the rev folder too: everything the run writes stays in it
%     cache_dir    <rev folder>/retune_cache (path loss and gain caches)
%
%   Errors: retune:revFolder (no such folder, a name that isn't rev<N>, a
%   missing input file).
%
%   Built-ins: regexp, isfolder, isfile, fileparts.

arguments
    rev_folder (1, 1) string
end

rev_folder = strip(rev_folder, "right", filesep);
if ~isfolder(rev_folder)
    error("retune:revFolder", "Rev folder not found: %s", rev_folder);
end
s = dir(rev_folder);
rev_folder = string(s(1).folder);                 % absolute path
[~, name] = fileparts(rev_folder);
tok = regexp(name, "^[Rr][Ee][Vv](\d+)$", "tokens", "once");
if isempty(tok)
    error("retune:revFolder", "The rev folder must be named rev<N>, for example rev2; got %s.", name);
end
n = str2double(tok{1});
gmf = fullfile(rev_folder, "gmf_rev" + n + ".xlsx");
inputs = fullfile(rev_folder, "inputs_rev" + n + ".xlsx");
missing = [gmf; inputs];
missing = missing(~isfile(missing));
if ~isempty(missing)
    error("retune:revFolder", "%s needs gmf_rev%d.xlsx and inputs_rev%d.xlsx; missing: %s.", rev_folder, n, n, ...
        strjoin(missing, ", "));
end
r = struct(rev=n, gmf_xlsx=gmf, inputs_xlsx=inputs, rev_dir=rev_folder, work_root=rev_folder, ...
    cache_dir=fullfile(rev_folder, "retune_cache"));
end
