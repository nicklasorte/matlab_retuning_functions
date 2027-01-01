function result = start_retune_rev1(varargin)
%START_RETUNE_REV1 Download the code and run the retuning pipeline from two Excel files.
%   init_retune_starter_rev1.m downloads and calls this function. It:
%     1. Checks the settings, the MATLAB release, and the toolboxes.
%     2. Downloads the pipeline code, and the other code repositories at
%        their pinned commits, into code_folder. No account is needed.
%     3. Copies the two Excel files to <folder>/runs/rev<rev_number>, named
%        as the pipeline expects. With no Excel files, it makes a small
%        made-up example.
%     4. Checks the inputs workbook, and Python when the workbook needs it.
%     5. Runs the pipeline (retune_app_run_rev1).
%
%   result = start_retune_rev1("gmf_excel", "gmf.xlsx", "inputs_excel",
%   "inputs.xlsx", "rev_number", 2) takes any of the settings below as
%   name-value pairs. result is the pipeline's output struct; with check_only,
%   it holds only rev_dir.
%
%   A rev folder keeps the Excel files that it was made with: other files
%   under the same rev_number stop the run.
%
%   Errors: retuneStart:Matlab, retuneStart:Settings, retuneStart:Download,
%   retuneStart:Workbook, retuneStart:Python, and the pipeline's own errors.
%
%   Built-ins: gitclone, gitrepo, fetch, merge, createBranch, switchBranch,
%   sheetnames, pyenv, copyfile. Git is never run through system().
%
%   DRAFT//PRE-DECISIONAL.

arguments (Repeating)
    varargin    % name-value pairs; take_settings checks each one
end

% ---- Settings --------------------------------------------------------------
s.gmf_excel      = "";        % the GMF pull (.xlsx). "" with inputs_excel "" runs the made-up example
s.inputs_excel   = "";        % the inputs workbook (.xlsx)
s.pathloss_excel = "";        % optional: the path loss workbook of a run with the same inputs and rev number
s.rev_number     = 1;         % the run's number
s.folder         = "";        % where everything goes. "" is this file's folder
s.states         = "all";     % "all", "lower48", or "CA,NV"
s.workers        = 0;         % parallel workers. 0 for none
s.check_only     = false;     % true: check the workbook, print the job, and stop
s.terrain_folder = "";        % terrain tiles. "" is <folder>/terrain
s.code_folder    = "";        % downloaded code. "" is <folder>/code
s.cache_folder   = "";        % path loss and gain caches, shared by every rev. "" is <folder>/cache
s.version        = "main";    % "main" is the newest code. A commit repeats an older run
% ----------------------------------------------------------------------------

s = take_settings(s, varargin);
check_matlab(s);
rev_dir = fullfile(s.folder, "runs", "rev" + s.rev_number);

% The code
code = fullfile(s.code_folder, "matlab_retuning_functions");
used = get_repo("https://github.com/nicklasorte/matlab_retuning_functions.git", code, s.version);
addpath(fullfile(code, "app"), fullfile(code, "src", "pipeline"), fullfile(code, "src", "optimize"), fullfile(code, "examples"));
rehash
fprintf("Code: matlab_retuning_functions %s\n", extractBefore(used, 8));
retune_setup_rev1([], s.code_folder, fullfile(code, "config", "pipeline_dependencies_rev1.csv"));

% The Excel files
is_example = s.gmf_excel == "";
if is_example
    ex = fullfile(s.folder, "example");
    s.gmf_excel = fullfile(ex, "gmf_example.xlsx");
    s.inputs_excel = fullfile(ex, "inputs_example.xlsx");
    if ~isfile(s.gmf_excel) || ~isfile(s.inputs_excel)     % a new copy would count as other files
        make_retune_example_rev1(ex, fullfile(s.code_folder, "matlab_retuning_linkbudget", "tests", "fixtures", "config"));
    end
    fprintf("No Excel files are set, so this runs the made-up example in %s\n", ex);
end
if ~isfolder(rev_dir)
    mkdir(rev_dir);
end
put_file(s.gmf_excel, fullfile(rev_dir, "gmf_rev" + s.rev_number + ".xlsx"));
put_file(s.inputs_excel, fullfile(rev_dir, "inputs_rev" + s.rev_number + ".xlsx"));
if s.pathloss_excel ~= ""
    put_file(s.pathloss_excel, fullfile(rev_dir, "stage_2a_pathloss_rev" + s.rev_number + ".xlsx"));
end
check_workbook(s.inputs_excel);

fprintf("Job: rev %d, states %s, %d workers\n  GMF: %s\n  inputs: %s\n  results: %s\n", s.rev_number, s.states, s.workers, ...
    s.gmf_excel, s.inputs_excel, rev_dir);
if s.check_only
    fprintf("check_only is true, so this stops here.\n");
    result = struct(rev_dir=rev_dir);
    return
end

% The terrain folder: matlab_itm reads this variable. A new pool copies the
% environment when it starts; an open pool's workers need it set.
if ~isfolder(s.terrain_folder)
    mkdir(s.terrain_folder);
end
setenv("MATLAB_ITM_TERRAIN_DIR", s.terrain_folder);
if s.workers > 0 && ~isempty(gcp("nocreate"))
    wait(parfevalOnAll(gcp("nocreate"), @setenv, 0, "MATLAB_ITM_TERRAIN_DIR", s.terrain_folder));
end
result = retune_app_run_rev1([], struct(rev_folder=rev_dir, states=s.states, workers=s.workers, ...
    code_folder=s.code_folder, cache_folder=s.cache_folder));
end

% ------------------------------------------------------------------------
function s = take_settings(s, args)
if mod(numel(args), 2) ~= 0
    error("retuneStart:Settings", "Settings come as name-value pairs.");
end
for k = 1:2:numel(args)
    name = string(args{k});
    if ~isfield(s, name)
        error("retuneStart:Settings", "Unknown setting: %s. The settings are %s.", name, strjoin(string(fieldnames(s)), ", "));
    end
    s.(name) = args{k + 1};
end
files = ["gmf_excel", "inputs_excel", "pathloss_excel"];
for name = [files, "folder", "states", "terrain_folder", "code_folder", "cache_folder", "version"]
    v = string(s.(name));
    if isempty(v), v = ""; end                     % string('') is ""; string([]) is empty
    s.(name) = strtrim(v);
end
for name = ["rev_number", "workers"]
    v = s.(name);
    if ~(isnumeric(v) && isscalar(v) && v >= 0 && v == round(v))
        error("retuneStart:Settings", "%s must be a whole number, 0 or more.", name);
    end
end
if ~((islogical(s.check_only) || isnumeric(s.check_only)) && isscalar(s.check_only))
    error("retuneStart:Settings", "check_only must be true or false.");
end
if ~matches(s.version, "main" | regexpPattern("[0-9a-f]{7,40}"))
    error("retuneStart:Settings", "version must be ""main"" or a commit, 7 or more characters.");
end
if (s.gmf_excel == "") ~= (s.inputs_excel == "")
    error("retuneStart:Settings", "Set both gmf_excel and inputs_excel, or neither for the made-up example.");
end
if s.pathloss_excel ~= "" && s.gmf_excel == ""
    error("retuneStart:Settings", "pathloss_excel needs gmf_excel and inputs_excel.");
end
if s.folder == ""
    s.folder = string(fileparts(mfilename("fullpath")));
end
s.folder = whole_path(s.folder, string(pwd));
defaults = ["terrain_folder", "terrain"; "code_folder", "code"; "cache_folder", "cache"];
for k = 1:3
    if s.(defaults(k, 1)) == ""
        s.(defaults(k, 1)) = fullfile(s.folder, defaults(k, 2));
    end
    s.(defaults(k, 1)) = whole_path(s.(defaults(k, 1)), s.folder);
end
for name = files
    if s.(name) ~= ""
        s.(name) = whole_path(s.(name), s.folder);
        if ~isfile(s.(name))
            error("retuneStart:Settings", "%s: no file at %s.", name, s.(name));
        end
        if ~endsWith(s.(name), ".xlsx", IgnoreCase=true)
            error("retuneStart:Settings", "%s must be an .xlsx file: %s.", name, s.(name));
        end
    end
end
end

function p = whole_path(p, base)
% A relative path starts at base
if ~java.io.File(char(p)).isAbsolute()
    p = fullfile(base, p);
end
p = string(p);
end

function check_matlab(s)
if isMATLABReleaseOlderThan("R2025b")
    error("retuneStart:Matlab", "This needs MATLAB R2025b or later. This is %s.", version("-release"));
end
need = ["Mapping Toolbox", "MAP_Toolbox"; "Signal Processing Toolbox", "Signal_Toolbox"];
if s.workers > 0
    need = [need; "Parallel Computing Toolbox", "Distrib_Computing_Toolbox"];
end
have = string({ver().Name});
lost = need(~ismember(need(:, 1), have) | ~arrayfun(@(k) license("test", need(k, 2)), (1:size(need, 1)).'), 1);
if ~isempty(lost)
    error("retuneStart:Matlab", "Missing or not licensed: %s.", strjoin(lost, ", "));
end
end

function put_file(from, to)
% Copy an Excel file into the rev folder. The rev keeps the files it was made
% with, so another file under the same rev number stops the run.
if isfile(to)
    if isequal(read_bytes(from), read_bytes(to))
        return
    end
    error("retuneStart:Settings", "%s holds another version of %s. Use a new rev_number for new Excel files.", fileparts(to), from);
end
copyfile(from, to);
end

function b = read_bytes(file)
fid = fopen(file, "r");
if fid < 0
    error("retuneStart:Settings", "Can't read %s.", file);
end
c = onCleanup(@() fclose(fid));
b = fread(fid, Inf, "*uint8");
end

function check_workbook(file)
% The sheets every run needs, and Python with ortools when step 3 uses CP-SAT.
% The pipeline checks the values before its first stage.
need = ["radar_systems", "tx_emission_masks", "rx_selectivity", "pair_inputs", "run_settings", "gmf_equipment_map", ...
    "ga_settings", "pipeline_settings", "gmf_exclusions", "gmf_shared_locations"];
lost = setdiff(need, sheetnames(file), "stable");
if ~isempty(lost)
    error("retuneStart:Workbook", "%s has no sheet named %s.", file, strjoin(lost, ", "));
end
C = string(readcell(file, Sheet="pipeline_settings"));
engine = C(C(:, 1) == "step3_engine", 2);
if isempty(engine) || strtrim(engine(1)) ~= "cpsat"
    return
end
py = string(pyenv().Executable);
if py == "" || ~isfile(py)
    error("retuneStart:Python", "The inputs workbook uses the CP-SAT solver, which needs Python 3. Install it, set it with pyenv(Version=""<path>""), and run again.");
end
[status, ~] = system("""" + py + """ -c ""import ortools""");
if status ~= 0
    error("retuneStart:Python", "Python at %s has no ortools. In a terminal, run: ""%s"" -m pip install --user ortools", py, py);
end
end

function commit = get_repo(url, folder, ref)
% A copy of a repository at a commit, or at the newest code ("main"). A copy
% that is already at its commit needs no network.
if ~isfolder(fullfile(folder, ".git"))
    if isfolder(folder) && numel(dir(folder)) > 2
        error("retuneStart:Download", "%s has files but isn't a download of %s. Move it, and run again.", folder, url);
    end
    if ~isfolder(fileparts(folder))
        mkdir(fileparts(folder));
    end
    fprintf("Downloading %s\n", url);
    for t = 1:3
        try
            gitclone(url, folder);
            break
        catch e
            if isfolder(folder)
                rmdir(folder, "s");
            end
            if t == 3
                error("retuneStart:Download", "Couldn't download %s: %s. Check the network, and that it allows github.com.", url, e.message);
            end
            pause(2*t);
        end
    end
end
r = gitrepo(folder);
commit = string(r.LastCommit.ID);
if ref ~= "main" && startsWith(commit, ref)
    return
end
if ~isempty(r.ModifiedFiles)
    error("retuneStart:Download", "%s has changes of its own, so it can't be updated. Move that folder, and run again.", folder);
end
try
    fetch(r);
catch e
    if ref == "main"
        warning("retuneStart:Offline", "Can't reach %s, so this uses the copy that is here: %s", url, e.message);
        return
    end
    error("retuneStart:Download", "Can't reach %s to get commit %s: %s", url, ref, e.message);
end
try
    if ref == "main"
        if string(r.CurrentBranch.Name) ~= "main"
            switchBranch(r, "main");
        end
        merge(r, "origin/main");
    else
        name = "pin_" + ref;
        try
            createBranch(r, name, StartPoint=ref);
        catch                                      % made by an earlier run
        end
        switchBranch(r, name);
    end
catch e
    error("retuneStart:Download", "Couldn't move %s to %s: %s. Delete that folder, and run again.", folder, ref, e.message);
end
commit = string(gitrepo(folder).LastCommit.ID);
if ref ~= "main" && ~startsWith(commit, ref)
    error("retuneStart:Download", "%s is at %s, not %s.", folder, extractBefore(commit, 8), ref);
end
end
