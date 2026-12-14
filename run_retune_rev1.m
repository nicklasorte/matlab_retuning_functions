%run_retune_rev1  Run the whole retuning pipeline on a rev folder. This file is all you download.
%
%   How to use it (a computer with MATLAB R2025b):
%     1. Download this one file. No clone needed.
%     2. Make a folder named rev<N>, for example C:\retune\rev2, holding the
%        two Excel files that aren't public, named for the rev:
%          gmf_rev<N>.xlsx     the GMF pull
%          inputs_rev<N>.xlsx  the inputs workbook (link budget
%                              configuration, GA and pipeline settings,
%                              GMF review lists)
%     3. Set rev_folder, states, and workers below, and run this file.
%
%   It downloads the pipeline code (matlab_retuning_functions at
%   pipeline_ref) into external\ beside the rev folder; the pipeline then
%   downloads the other code repos at their pinned commits. Outputs go in
%   the rev folder (inputs, step1, step2, step3, pipeline_summary.txt);
%   path loss and gain caches go in retune_cache beside it, shared by every
%   rev. The first run also downloads terrain and computes path loss, which
%   can take hours and tens of GB of disk for the lower 48. A rerun skips
%   every stage whose inputs didn't change. The outputs hold GMF data: keep
%   the folders private.
%
%   Needs the Mapping, Parallel Computing, and Signal Processing toolboxes
%   and access to GitHub. The compiled app (app/retune_app_rev1.m) runs the
%   same thing on a computer with only the MATLAB Runtime.

% ---- Settings --------------------------------------------------------------
rev_folder   = "";              % a folder named rev<N> with gmf_rev<N>.xlsx and inputs_rev<N>.xlsx
states       = "all";           % "all", or two-letter states separated by commas ("CA,NV")
workers      = 4;               % parallel pool size; 0 for none
pipeline_ref = "b41a7fe";       % pipeline code commit; "main" for the newest
% ----------------------------------------------------------------------------

if rev_folder == ""
    error("retune:runSettings", "Set rev_folder at the top of run_retune_rev1.m.");
end
if ~isfolder(rev_folder)
    error("retune:runSettings", "Rev folder not found: %s", rev_folder);
end
rev_parent = fileparts(strip(string(rev_folder), "right", filesep));
code = get_pipeline_code(rev_parent, pipeline_ref);
addpath(fullfile(code, "app"), fullfile(code, "src", "pipeline"), fullfile(code, "src", "optimize"));
retune_app_run_rev1([], struct(rev_folder=string(rev_folder), states=string(states), workers=workers));

function code = get_pipeline_code(parent, ref)
% The pipeline code at ref, in <parent>/external/matlab_retuning_functions:
% cloned on first use and moved to ref (a local pin_<ref> branch).
% Built-ins: gitclone, gitrepo, fetch, merge, createBranch, switchBranch (no
% git through system()).
code = fullfile(parent, "external", "matlab_retuning_functions");
url = "https://github.com/nicklasorte/matlab_retuning_functions.git";
if ~isfolder(fullfile(code, ".git"))
    if ~isfolder(fileparts(code))
        mkdir(fileparts(code));
    end
    fprintf("Downloading the pipeline code into %s\n", code);
    gitclone(url, code);
end
r = gitrepo(code);
if ref == "main"
    fetch(r);
    switchBranch(r, "main");
    merge(r, "origin/main");
elseif ~startsWith(r.LastCommit.ID, ref)
    if ~isempty(r.ModifiedFiles)
        error("retune:dependency", "%s has uncommitted changes; can't move it to %s.", code, ref);
    end
    pin = "pin_" + ref;
    try
        switchBranch(r, pin);
    catch
        try
            createBranch(r, pin, StartPoint=ref);
        catch
            fetch(r);
            createBranch(r, pin, StartPoint=ref);
        end
        switchBranch(r, pin);
    end
    r = gitrepo(code);
    if ~startsWith(r.LastCommit.ID, ref)
        error("retune:dependency", "The pipeline code is at %s, not %s.", extractBefore(r.LastCommit.ID, 8), ref);
    end
end
fprintf("Pipeline code: %s\n", extractBefore(r.LastCommit.ID, 8));
end
