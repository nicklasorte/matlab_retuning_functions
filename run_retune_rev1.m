%run_retune_rev1  Run the whole retuning pipeline from two Excel files.
%
%   How to use it:
%     1. Clone this repo. Open MATLAB R2025b.
%     2. Set the five lines under "Settings" below. You need two Excel
%        files that aren't in this repo: the GMF pull and the inputs
%        workbook (link budget configuration, GA and pipeline settings,
%        GMF review lists).
%     3. Run this file. The first run downloads the other code repos at
%        their pinned commits (config/pipeline_dependencies_rev1.csv) and
%        computes path loss, which can take hours for a national run. Later
%        runs reuse every stage whose inputs didn't change.
%
%   Outputs go to <work_folder>/data/rev<rev>/: step1 (clean GMF records),
%   step2 (path loss, gain, link budget), step3 (plans), and
%   pipeline_summary.txt. Keep the work folder outside this repo: the
%   outputs hold GMF data.

% ---- Settings --------------------------------------------------------------
gmf_xlsx    = "";               % the GMF Excel pull
inputs_xlsx = "";               % the inputs workbook
rev         = 1;                % output folder data/rev<rev>
states      = "all";            % "all", or a list of two-letter states
work_folder = "";               % folder for outputs, caches, and downloaded repos
% ----------------------------------------------------------------------------

if gmf_xlsx == "" || inputs_xlsx == "" || work_folder == ""
    error("retune:runSettings", "Set gmf_xlsx, inputs_xlsx, and work_folder at the top of run_retune_rev1.m.");
end
here = fileparts(mfilename("fullpath"));
addpath(fullfile(here, "src", "pipeline"), fullfile(here, "src", "optimize"));
result = retune_pipeline_rev1([], gmf_xlsx=gmf_xlsx, inputs_xlsx=inputs_xlsx, rev=rev, states=states, work_root=work_folder);
disp(result.summary)
