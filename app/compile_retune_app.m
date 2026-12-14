function results = compile_retune_app(options)
%compile_retune_app  Compile retune_app from the bundle folder this file is in (make_app_bundle_rev1).
%
%   results = compile_retune_app() builds build\app\retune_app.exe from
%   retune\app\retune_app_rev1.m, with retune\, external\, and generated\
%   packaged in. Run it in MATLAB on the Windows build computer, from any
%   folder. Needs MATLAB R2025b, MATLAB Compiler, and the toolboxes the
%   pipeline uses (Mapping, Parallel Computing, Statistics and Machine
%   Learning, Signal Processing, Antenna, Phased Array System).
%
%   Name-value option: installer (false), also build an installer that
%   downloads the MATLAB Runtime on the server.
%
%   Built-ins: genpath (leaves out private folders, which MATLAB finds next
%   to their callers), compiler.build.StandaloneApplicationOptions,
%   compiler.build.standaloneApplication, compiler.package.installer.

arguments
    options.installer (1, 1) logical = false
end

b = string(fileparts(mfilename("fullpath")));
for p = ["retune", "external", "generated"]
    if ~isfolder(fullfile(b, p))
        error("retune:build", "%s has no %s folder; run this file from the unzipped bundle.", b, p);
    end
    addpath(genpath(fullfile(b, p)));
end
rehash;
main = fullfile(b, "retune", "app", "retune_app_rev1.m");
opts = compiler.build.StandaloneApplicationOptions(main, OutputDir=fullfile(b, "build", "app"), ...
    ExecutableName="retune_app", AdditionalFiles={char(fullfile(b, "retune")), char(fullfile(b, "external")), ...
    char(fullfile(b, "generated"))}, Verbose="off");
results = compiler.build.standaloneApplication(opts);
fprintf("Built %s\n", strjoin(string(results.Files), ", "));
if options.installer
    compiler.package.installer(results, OutputDir=fullfile(b, "build", "installer"), RuntimeDelivery="web", ...
        ApplicationName="Retuning pipeline");
    fprintf("Installer in %s\n", fullfile(b, "build", "installer"));
end
end
