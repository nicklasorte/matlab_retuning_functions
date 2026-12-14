%run_retune_rev1  Run the whole retuning pipeline from two Excel files. This file is all you download.
%
%   How to use it:
%     1. Download this one file (no clone needed). Open MATLAB R2025b.
%     2. Set the lines under "Settings" below. You need two Excel files
%        that aren't public: the GMF pull and the inputs workbook (link
%        budget configuration, GA and pipeline settings, GMF review lists).
%     3. Run this file. It downloads the pipeline code
%        (matlab_retuning_functions, at pipeline_ref) into
%        <work_folder>/external, and the pipeline then downloads the other
%        code repos at their pinned commits. The first run also downloads
%        terrain and computes path loss, which can take hours for a
%        national run and tens of GB of disk for terrain. Later runs reuse
%        every stage whose inputs didn't change.
%
%   Outputs go to <work_folder>/data/rev<rev>/: inputs (the workbook
%   sheets), step1 (clean GMF records), step2 (path loss, gain, link
%   budget), step3 (plans), and pipeline_summary.txt. The outputs hold GMF
%   data: keep the work folder private.
%
%   Needs MATLAB R2025b with the Mapping, Parallel Computing, and
%   Statistics and Machine Learning toolboxes, and access to GitHub.

% ---- Settings --------------------------------------------------------------
gmf_xlsx     = "";              % the GMF Excel pull
inputs_xlsx  = "";              % the inputs workbook
rev          = 1;               % output folder data/rev<rev>
states       = "all";           % "all", or a list of two-letter states
work_folder  = "";              % folder for outputs, caches, and downloaded repos
pipeline_ref = "bf72854";       % pipeline code commit; "main" for the newest
% ----------------------------------------------------------------------------

if gmf_xlsx == "" || inputs_xlsx == "" || work_folder == ""
    error("retune:runSettings", "Set gmf_xlsx, inputs_xlsx, and work_folder at the top of run_retune_rev1.m.");
end
if ~isfolder(work_folder)
    mkdir(work_folder);
end
code = get_pipeline_code(work_folder, pipeline_ref);
addpath(fullfile(code, "src", "pipeline"), fullfile(code, "src", "optimize"));
result = retune_pipeline_rev1([], gmf_xlsx=gmf_xlsx, inputs_xlsx=inputs_xlsx, rev=rev, states=states, work_root=work_folder);
disp(result.summary)

function code = get_pipeline_code(work_folder, ref)
% The pipeline code at ref: cloned into <work_folder>/external on first use
% and moved to ref (a local pin_<ref> branch) when it isn't there yet.
% Built-ins: gitclone, gitrepo, fetch, createBranch, switchBranch (no git
% through system()).
code = fullfile(work_folder, "external", "matlab_retuning_functions");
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
end
if ref ~= "main" && ~startsWith(r.LastCommit.ID, ref)
    error("retune:dependency", "The pipeline code is at %s, not %s.", extractBefore(r.LastCommit.ID, 8), ref);
end
fprintf("Pipeline code: %s\n", extractBefore(r.LastCommit.ID, 8));
end
