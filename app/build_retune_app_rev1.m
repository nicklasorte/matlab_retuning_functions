function results = build_retune_app_rev1(options)
%build_retune_app_rev1  Compile the retuning server app (retune_app) with MATLAB Compiler.
%
%   results = build_retune_app_rev1() builds retune_app, a standalone
%   application for the free MATLAB Runtime, from this repo and the code
%   repos it depends on:
%
%     1. Downloads the dependency repos at their pinned commits
%        (config/pipeline_dependencies_rev1.csv) into <output_dir>/external
%        (retune_setup_rev1).
%     2. Writes retune_build_info_rev1.m: the commit of this repo and of
%        every dependency, so the compiled app records which code made each
%        output (a compiled app can't read .git folders).
%     3. Compiles app/retune_app_rev1.m with the code and the data files the
%        code opens by name at run time, which dependency analysis can't
%        find on its own: each dependency's data/, config/, and private/
%        folders (ITU-R maps, VCP tables, GMF system names, the output
%        schema).
%
%   Name-value options:
%     output_dir   build folder (<repo>/build/retune_app)
%     installer    also build an installer that downloads the MATLAB
%                  Runtime on the target computer (false)
%     allow_dirty  build even with uncommitted changes in this repo; the
%                  recorded commit then doesn't match the code (false)
%
%   Compiled apps are platform-specific: build on Windows for a Windows
%   server. The build computer needs MATLAB R2025b, MATLAB Compiler, and
%   the toolboxes the pipeline uses (Mapping, Parallel Computing,
%   Statistics and Machine Learning, Signal Processing, Antenna, Phased
%   Array System). The server needs the MATLAB Runtime R2025b, which the
%   installer can fetch, and internet access for terrain tiles.
%   matlab_itm packages ITU-R maps that ITU doesn't allow redistributing:
%   keep the app inside your organization.
%
%   Built-ins: compiler.build.StandaloneApplicationOptions,
%   compiler.build.standaloneApplication, compiler.package.installer,
%   gitrepo.

arguments
    options.output_dir (1, 1) string = ""
    options.installer (1, 1) logical = false
    options.allow_dirty (1, 1) logical = false
end

root = string(fileparts(fileparts(mfilename("fullpath"))));
if options.output_dir == ""
    options.output_dir = fullfile(root, "build", "retune_app");
end
if ~isfolder(options.output_dir)
    mkdir(options.output_dir);
end
addpath(fullfile(root, "src", "pipeline"), fullfile(root, "src", "optimize"), fullfile(root, "app"));

% ---- Code commit of this repo ----------------------------------------------
r = gitrepo(root);
if ~isempty(r.ModifiedFiles) && ~options.allow_dirty
    error("retune:build", "This repo has uncommitted changes; commit them, or set allow_dirty=true.");
end
code_commit = string(r.LastCommit.ID);

% ---- 1. Dependencies at their pins ----------------------------------------
ext = fullfile(options.output_dir, "external");
deps = retune_setup_rev1([], ext, fullfile(root, "config", "pipeline_dependencies_rev1.csv"));

% ---- 2. Build info ----------------------------------------------------------
gen = fullfile(options.output_dir, "generated");
if ~isfolder(gen)
    mkdir(gen);
end
q = @(v) """" + replace(string(v), """", """""") + """";
lines = [
    "function [deps, code_commit] = retune_build_info_rev1()"
    "%retune_build_info_rev1  Commits the compiled app was built from (written by build_retune_app_rev1)."
    "%   Built " + string(datetime("now", Format="yyyy-MM-dd HH:mm")) + " on " + string(computer) + "."
    "deps = table(" + "[" + strjoin(q(deps.name), "; ") + "], [" + strjoin(q(deps.ref), "; ") + "], [" + ...
        strjoin(q(deps.commit), "; ") + "], VariableNames=[""name"", ""ref"", ""commit""]);"
    "code_commit = " + q(extractBefore(code_commit, 8)) + ";"
    "end"];
writelines(lines, fullfile(gen, "retune_build_info_rev1.m"));
addpath(gen);
rehash;

% ---- 3. Compile -------------------------------------------------------------
extra = [fullfile(root, "src", "pipeline"); fullfile(root, "src", "optimize"); fullfile(root, "app", "retune_app_run_rev1.m"); gen];
for k = 1:height(deps)    % each dependency's run-time data; built-ins considered: dependency analysis misses files opened by name
    for p = split(deps.paths(k), ";")'
        base = fullfile(ext, deps.name(k), p);
        for sub = ["data", "config", "private"]
            if isfolder(fullfile(base, sub))
                extra(end + 1, 1) = fullfile(base, sub); %#ok<AGROW> a few folders
            end
        end
    end
end
opts = compiler.build.StandaloneApplicationOptions(fullfile(root, "app", "retune_app_rev1.m"), ...
    OutputDir=fullfile(options.output_dir, "app"), ExecutableName="retune_app", AdditionalFiles=cellstr(extra), ...
    Verbose="off");
results = compiler.build.standaloneApplication(opts);
fprintf("Built %s\nCode %s; dependencies: %s\n", strjoin(string(results.Files), ", "), extractBefore(code_commit, 8), ...
    strjoin(deps.name + "@" + deps.commit, ", "));
if options.installer
    compiler.package.installer(results, OutputDir=fullfile(options.output_dir, "installer"), RuntimeDelivery="web", ...
        ApplicationName="Retuning pipeline");
    fprintf("Installer in %s\n", fullfile(options.output_dir, "installer"));
end
end
