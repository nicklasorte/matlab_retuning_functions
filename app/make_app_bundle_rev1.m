function info = make_app_bundle_rev1(options)
%make_app_bundle_rev1  Gather everything the server app needs into one folder (and a zip) for compiling on Windows.
%
%   info = make_app_bundle_rev1() needs no MATLAB Compiler. It writes
%   <output_dir>/retune_app_bundle_rev1/, which holds:
%
%     compile_retune_app.m   run this in MATLAB on the Windows build computer
%     README.txt             what the folder holds and how to compile and run
%     retune/                this repo's app/, src/pipeline/, src/optimize/
%     external/<repo>/       each dependency at its pinned commit
%                            (config/pipeline_dependencies_rev1.csv): its code
%                            folders, plus the data/, config/, and private/
%                            folders its code opens by name
%     generated/             retune_build_info_rev1.m: the commits, so the app
%                            records which code made each output
%
%   and zips it to retune_app_bundle_rev1.zip. Each repo keeps its own
%   layout, because its code finds its data relative to itself (for example
%   src/../config/). Tests, docs, and .git folders are left out. The
%   folder holds public code only; no GMF data or study inputs.
%
%   Name-value options:
%     output_dir   where to write the folder and the zip (<repo>/build)
%     allow_dirty  bundle even with uncommitted changes in this repo; the
%                  recorded commit then doesn't match the code (false)
%
%   info: folder, zip, code_commit, deps (name, ref, commit), n_files.
%
%   Built-ins: gitrepo, copyfile, zip, writelines.

arguments
    options.output_dir (1, 1) string = ""
    options.allow_dirty (1, 1) logical = false
end

root = string(fileparts(fileparts(mfilename("fullpath"))));
if options.output_dir == ""
    options.output_dir = fullfile(root, "build");
end
addpath(fullfile(root, "src", "pipeline"), fullfile(root, "src", "optimize"));
r = gitrepo(root);
if ~isempty(r.ModifiedFiles) && ~options.allow_dirty
    error("retune:build", "This repo has uncommitted changes; commit them, or set allow_dirty=true.");
end
code_commit = string(r.LastCommit.ID);

b = fullfile(options.output_dir, "retune_app_bundle_rev1");
if isfolder(b)
    rmdir(b, "s");
end
mkdir(b);

% ---- This repo --------------------------------------------------------------
for p = ["app", fullfile("src", "pipeline"), fullfile("src", "optimize"), "config"]
    copyfile(fullfile(root, p), fullfile(b, "retune", p));
end

% ---- Dependencies at their pins ----------------------------------------------
clones = fullfile(options.output_dir, "external_clones");
deps = retune_setup_rev1([], clones, fullfile(root, "config", "pipeline_dependencies_rev1.csv"));
skip = ["tests", "test", "docs", ".git", ".github", "build", "test_data"];
for k = 1:height(deps)    % each repo; built-ins considered: copyfile copies a folder, so code folders are copied file by file below
    src = fullfile(clones, deps.name(k));
    dst = fullfile(b, "external", deps.name(k));
    for p = split(deps.paths(k), ";")'
        copy_code(fullfile(src, p), fullfile(dst, p), skip);
    end
    for sub = ["data", "config", "private"]
        if isfolder(fullfile(src, sub))
            copyfile(fullfile(src, sub), fullfile(dst, sub));
        end
    end
end

% ---- Build info ---------------------------------------------------------------
gen = fullfile(b, "generated");
mkdir(gen);
q = @(v) """" + replace(string(v), """", """""") + """";
writelines([
    "function [deps, code_commit] = retune_build_info_rev1()"
    "%retune_build_info_rev1  Commits the compiled app was built from (written by make_app_bundle_rev1)."
    "%   Bundled " + string(datetime("now", Format="yyyy-MM-dd HH:mm")) + "."
    "deps = table([" + strjoin(q(deps.name), "; ") + "], [" + strjoin(q(deps.ref), "; ") + "], [" + ...
        strjoin(q(deps.commit), "; ") + "], VariableNames=[""name"", ""ref"", ""commit""]);"
    "code_commit = " + q(extractBefore(code_commit, 8)) + ";"
    "end"], fullfile(gen, "retune_build_info_rev1.m"));

% ---- Compile script and README -------------------------------------------------
copyfile(fullfile(root, "app", "compile_retune_app.m"), fullfile(b, "compile_retune_app.m"));
writelines([
    "Retuning pipeline server app: everything needed to compile it, in one folder."
    "Pipeline code " + extractBefore(code_commit, 8) + "; dependencies: " + strjoin(deps.name + "@" + deps.commit, ", ") + "."
    ""
    "Compile (Windows build computer with MATLAB R2025b and MATLAB Compiler):"
    "  1. Unzip this folder anywhere."
    "  2. In MATLAB, cd to the folder and run:  compile_retune_app"
    "     (or compile_retune_app(installer=true) for an installer that fetches the MATLAB Runtime)."
    "  3. The app is in build\app\retune_app.exe."
    ""
    "Run (server with the MATLAB Runtime R2025b and internet access for terrain):"
    "  Make a folder named rev<N> (for example rev2) holding gmf_rev<N>.xlsx and inputs_rev<N>.xlsx."
    "  Window:       retune_app.exe"
    "  Command line: retune_app.exe C:\retune\rev2 all 8      (rev folder, states, workers)"
    "  Outputs go in the rev folder; path loss and gain caches in retune_cache beside it."
    "  Terrain tiles go to C:\propagation_cache\matlab_itm (or MATLAB_ITM_CACHE); expect tens of GB for the lower 48."
    ""
    "The app includes ITU-R maps (matlab_itm data) that ITU doesn't allow redistributing: keep it inside your organization."
    ], fullfile(b, "README.txt"));

z = fullfile(options.output_dir, "retune_app_bundle_rev1.zip");
if isfile(z)
    delete(z);
end
zip(z, b, options.output_dir);
n = numel(dir(fullfile(b, "**", "*.*"))) - numel(dir(fullfile(b, "**")));
info = struct(folder=b, zip=z, code_commit=extractBefore(code_commit, 8), deps=deps(:, ["name", "ref", "commit"]), n_files=n);
fprintf("Bundle: %s\nZip: %s\n", b, z);
end

function copy_code(src, dst, skip)
% Copy a code folder: .m files and subfolders, without tests, docs, or .git.
if ~isfolder(dst)
    mkdir(dst);
end
d = dir(src);
for k = 1:numel(d)    % one entry at a time; built-ins considered: copyfile copies a whole folder with no filter
    n = string(d(k).name);
    if n == "." || n == ".."
        continue
    end
    if d(k).isdir
        if ~ismember(lower(n), skip)
            copy_code(fullfile(src, n), fullfile(dst, n), skip);
        end
    elseif endsWith(n, ".m")
        copyfile(fullfile(src, n), fullfile(dst, n));
    end
end
end
