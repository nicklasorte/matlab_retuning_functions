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
%   The rev folder gets the outputs (inputs, step1, step2, step3,
%   stage records, pipeline_summary.txt) and a run log. Three folders can
%   be shared by every rev; each defaults to a place inside the rev folder
%   or on the machine:
%     code_folder     the pipeline code (matlab_retuning_functions at
%                     pipeline_ref) and the other code repos at their
%                     pinned commits; a repo already at its pin isn't
%                     downloaded again (default <rev_folder>\external)
%     cache_folder    path loss and gain caches, keyed by their inputs, so
%                     a new rev reuses every path it shares with an earlier
%                     one (default <rev_folder>\retune_cache)
%     terrain_folder  terrain tiles (default: the matlab_itm cache,
%                     C:\propagation_cache\matlab_itm\terrain on Windows,
%                     ~/.matlab_itm/terrain elsewhere); the first run
%                     downloads them, which can take hours and tens of GB
%                     of disk for the lower 48
%   A rerun skips every stage whose inputs didn't change. Path loss also
%   saves stage_2a_pathloss_rev<N>.xlsx in the rev folder: only the ITM
%   path loss, takeoff angles, and transmitter and receiver serials. A run
%   that finds it (made with the same inputs) uses those values instead of
%   terrain. To let someone run without terrain, send the two Excel files
%   above plus that workbook; they keep the rev<N> folder name and
%   pipeline_ref. The outputs, caches, and workbook hold GMF data: keep
%   them private.
%
%   The shared folders are picked by machine (Settings): Nick's Mac uses
%   ~/retuning and terrain on an external drive (the SSD first, else the
%   hard drive; new tiles are copied to the other drive after the run; it
%   stops if neither is mounted); any other computer uses the server folders. Change
%   that block for your own computer.
%
%   Needs the Mapping, Parallel Computing, and Signal Processing toolboxes
%   and access to GitHub. The compiled app (app/retune_app_rev1.m) runs the
%   same thing on a computer with only the MATLAB Runtime.

% ---- Settings --------------------------------------------------------------
rev_folder     = "";              % a folder named rev<N> with gmf_rev<N>.xlsx and inputs_rev<N>.xlsx
states         = "all";           % "all", "lower48", or two-letter states separated by commas ("CA,NV")
workers        = 4;               % parallel pool size; 0 for none
tf_itm_dll     = false;           % true: path loss from SEADLib's ITM DLL (Windows only) with the
                                  % USGS terrain in seadlib_dir, and smooth-earth takeoff angles;
                                  % false: matlab_itm with its own terrain tiles
seadlib_dir    = "C:\USGS";        % SEADLib.dll and the USGS terrain (used only when tf_itm_dll is true)
pipeline_ref   = "620bd2a";       % pipeline code commit; "main" for the newest

% Shared folders, picked by machine. Change these for your own computer.
%   code_folder     where the code repos are downloaded; "" for <rev_folder>\external
%   terrain_folder  where terrain tiles are downloaded; "" for the matlab_itm cache
%                   (C:\propagation_cache\matlab_itm\terrain on Windows, ~/.matlab_itm/terrain elsewhere)
%   cache_folder    path loss and gain caches, shareable by every rev; "" for <rev_folder>\retune_cache
mac_root     = "/Users/nicklasorte/retuning";                      % Nick's Mac
mac_terrains = ["/Volumes/Terrain/Matlab_Terrain"                   % SSD (Mokin enclosure), used first
                "/Volumes/Seagate Backup Plus Drive/Matlab_Terrain"]; % hard drive, used if the SSD isn't plugged in
mirror_terrain = "";                                              % the other drive, updated after the run
if ismac && isfolder(mac_root)
    % Nick's Mac: terrain on an external drive (the lower 48 needs about
    % 100 GB, more than the internal disk has free). Both drives keep a
    % full copy: the run uses the first one plugged in, and new tiles are
    % copied to the other one afterwards if it's plugged in too.
    mounted = mac_terrains(arrayfun(@(p) isfolder(fileparts(p)), mac_terrains));
    if isempty(mounted)
        error("retune:runSettings", "No terrain drive is mounted: %s", strjoin(fileparts(mac_terrains), ", "));
    end
    code_folder    = fullfile(mac_root, "code");
    terrain_folder = mounted(1);
    cache_folder   = fullfile(mac_root, "cache");
    if numel(mounted) > 1
        mirror_terrain = mounted(2);
    end
elseif ispc && isfolder("Z:\") && isfolder("P:\")
    % Nick's Windows server
    code_folder    = "Z:\Matlab_Repos";
    terrain_folder = "P:\Matlab_Terrain";
    cache_folder   = "";
else
    % Any other computer: set the three folders here for it. Without this,
    % Z:\ and P:\ would become ordinary folder names on a Mac or Linux
    % machine (red team RT-11).
    error("retune:runSettings", "This computer isn't Nick's Mac or server: set code_folder, terrain_folder, and cache_folder for it in the Settings block of run_retune_rev1.m.");
end
% ----------------------------------------------------------------------------

if rev_folder == ""
    error("retune:runSettings", "Set rev_folder at the top of run_retune_rev1.m.");
end
if ~isfolder(rev_folder)
    error("retune:runSettings", "Rev folder not found: %s", rev_folder);
end
if code_folder == ""
    code_folder = fullfile(strip(string(rev_folder), "right", filesep), "external");
end
if terrain_folder ~= ""
    % matlab_itm reads MATLAB_ITM_TERRAIN_DIR for its terrain tiles. A new
    % pool copies the environment when it starts; an open pool's workers
    % get it with parfevalOnAll. (Closing the pool instead breaks a batch
    % job: its workers can't start a new pool.)
    if ~isfolder(terrain_folder)
        mkdir(terrain_folder);
    end
    setenv("MATLAB_ITM_TERRAIN_DIR", string(terrain_folder));
    pool = gcp("nocreate");
    if ~isempty(pool)
        wait(parfevalOnAll(pool, @setenv, 0, "MATLAB_ITM_TERRAIN_DIR", string(terrain_folder)));
    end
    fprintf("Terrain tiles: %s\n", terrain_folder);
end
code = get_pipeline_code(string(code_folder), pipeline_ref);
addpath(fullfile(code, "app"), fullfile(code, "src", "pipeline"), fullfile(code, "src", "optimize"));
retune_app_run_rev1([], struct(rev_folder=string(rev_folder), states=string(states), workers=workers, ...
    code_folder=string(code_folder), cache_folder=string(cache_folder), tf_itm_dll=tf_itm_dll, ...
    seadlib_dir=string(seadlib_dir)));

if mirror_terrain ~= ""
    % Copy new tiles to the other drive so both keep a full copy. rsync adds
    % and updates files and never deletes; partial downloads are skipped.
    % (copyfile was considered: it copies everything again every time.)
    fprintf("Copying new terrain tiles to %s\n", mirror_terrain);
    [status, out] = system(sprintf('/usr/bin/rsync -a --exclude="*.part" "%s/" "%s/"', terrain_folder, mirror_terrain));
    if status ~= 0
        warning("retune:terrainMirror", "Terrain copy to %s failed (%d): %s", mirror_terrain, status, out);
    end
end

function code = get_pipeline_code(code_folder, ref)
% The pipeline code at ref, in <code_folder>/matlab_retuning_functions:
% cloned on first use and moved to ref (a local pin_<ref> branch).
% Built-ins: gitclone, gitrepo, fetch, merge, createBranch, switchBranch (no
% git through system()).
code = fullfile(code_folder, "matlab_retuning_functions");
url = "https://github.com/nicklasorte/matlab_retuning_functions.git";
if ref ~= "main" && startsWith(head_commit(code), ref)
    fprintf("Pipeline code: %s (already downloaded)\n", ref);    % no gitrepo: slow on a network drive
    return
end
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

function c = head_commit(folder)
% The checked-out commit, read from .git files ("" if unknown), so a repo
% already at its pin isn't opened with gitrepo. Same rules as
% retune_head_commit_rev1, which isn't on the path until the code is here.
c = "";
g = fullfile(folder, ".git");
if ~isfile(fullfile(g, "HEAD"))
    return
end
head = strtrim(string(fileread(fullfile(g, "HEAD"))));
if ~startsWith(head, "ref:")
    c = head;
    return
end
ref = strtrim(extractAfter(head, "ref:"));
if isfile(fullfile(g, ref))
    c = strtrim(string(fileread(fullfile(g, ref))));
elseif isfile(fullfile(g, "packed-refs"))
    tok = regexp(fileread(fullfile(g, "packed-refs")), "(?m)^([0-9a-f]{40}) " + regexptranslate("escape", ref) + "\s*$", "tokens", "once");
    if ~isempty(tok)
        c = string(tok{1});
    end
end
end
