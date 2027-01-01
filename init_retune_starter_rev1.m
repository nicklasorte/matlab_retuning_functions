%INIT_RETUNE_STARTER_REV1 Run the entire retuning pipeline from two Excel files.
%   1. Put this file and your two Excel files in one folder:
%        the GMF pull (one row per frequency assignment)
%        the inputs workbook (one sheet per input: link budget, bands, rules,
%        review lists, scenarios)
%      and, to skip terrain and path loss, the path loss workbook of the run.
%      The names are set below. These files aren't in this public repo.
%   2. Press Run.
%   To see it work without the files, set the three names to '': it runs a
%   small made-up example.
%
%   It downloads start_retune_rev1.m from GitHub, and that function
%   downloads the rest of the code, checks the inputs workbook, and runs the
%   pipeline: GMF cleaning, path loss, antenna gain, the link budget, the new
%   frequencies, and the scenarios. The terrain tiles it needs are downloaded
%   too. The results are in runs\rev<rev_number> in this folder, and in the
%   variable result. The total time is printed at the end. Run it again after
%   a stop: finished stages are reused.
%
%   Needs MATLAB R2025b, Mapping Toolbox, Signal Processing Toolbox, and, with
%   workers above 0, Parallel Computing Toolbox.
%   When the inputs workbook sets step3_engine to cpsat, it also needs
%   Python 3 with the ortools package. No GitHub account and no Git are needed.
%
%   The results hold GMF data. Keep this folder where GMF data may be kept.
%
%   DRAFT//PRE-DECISIONAL.

clear;
clc;
close all force;
format shortG
top_start_clock=datetime('now');
disp(strcat('Start Time:',string(top_start_clock)))
folder1=fileparts(mfilename('fullpath'));   %%%%%%%%The folder that holds this file
cd(folder1)
addpath(folder1)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Inputs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
gmf_excel='GMF_2690_3100_12142026.xlsx';       %%%%%%%%The GMF pull, in this folder
inputs_excel='retune_inputs_rev1.xlsx';        %%%%%%%%The inputs workbook, in this folder. It holds every study value and the scenarios
pathloss_excel='stage_2a_pathloss_rev47.xlsx';   %%%%%%%%The path loss of that run, in this folder. '' downloads terrain and calculates it (hours). It works only with the same Excel files, rev_number, states, and version
rev_number=47;               %%%%%%%%The results go in runs\rev<rev_number>. Use a new number for new Excel files
states='all';                %%%%%%%%'all', 'lower48', or two-letter states, for example 'CA,NV'
check_only=false;            %%%%%%%%true: download the code, check the Excel files, print the job, and stop
workers=4;                   %%%%%%%%Parallel workers. 0 for none. More than 0 needs Parallel Computing Toolbox
version='65102ef';           %%%%%%%%The code commit, so that a rerun uses the same code. 'main' for the newest
terrain_folder=fullfile(folder1,'terrain');   %%%%%%%%The terrain tiles are downloaded here (tens of GB). Not used with pathloss_excel

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Download the function
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
start_file=fullfile(folder1,'start_retune_rev1.m');
start_url='https://raw.githubusercontent.com/nicklasorte/matlab_retuning_functions/main/start_retune_rev1.m';
try
    websave([start_file '.txt'],start_url);   %%%%%%%%Under another name first, so that a failed download can't replace a good copy
    movefile([start_file '.txt'],start_file,'f');
    clear start_retune_rev1
    rehash
catch download_error
    if ~isfile(start_file)
        error('retuneStart:Download','Can''t download %s: %s',start_url,download_error.message)
    end
    warning('retuneStart:Offline','Can''t download the newest start_retune_rev1.m, so this uses the copy in this folder.')
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Now running the pipeline
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
result=start_retune_rev1('gmf_excel',gmf_excel,'inputs_excel',inputs_excel,'pathloss_excel',pathloss_excel, ...
    'rev_number',rev_number,'folder',folder1,'states',states,'workers',workers,'terrain_folder',terrain_folder,'check_only',check_only,'version',version);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Results and the total time
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
disp(strcat('Results:',result.rev_dir))
end_clock=datetime('now');
total_seconds=seconds(end_clock-top_start_clock);
disp(strcat('Stop Time:',string(end_clock)))
if total_seconds>3600
    disp(strcat('Total Hours:',num2str(total_seconds/3600)))
elseif total_seconds>60
    disp(strcat('Total Minutes:',num2str(total_seconds/60)))
else
    disp(strcat('Total Seconds:',num2str(total_seconds)))
end
disp('Done')
