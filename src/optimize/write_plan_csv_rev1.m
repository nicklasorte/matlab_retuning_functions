function files = write_plan_csv_rev1(app, s, out_file, opts)
%write_plan_csv_rev1  Save the final frequency plan and its delta F check to CSV.
%
%   files = write_plan_csv_rev1(app, s, out_file) writes two files from
%   the output of check_plan_delta_f_rev1:
%     out_file                      one row per radar: radar_id, moving,
%                                   current_freq_mhz, new_freq_mhz, moved,
%                                   n_rows, min_margin_mhz, pass, all_pass,
%                                   run_id
%     <out_file>_delta_f_check.csv  one row per directed delta F row, with
%                                   the three separations, margin, and pass
%   Numbers are written with 17 significant digits, so they read back
%   exactly. Both files are first written to temporary names in the same
%   folder, then each is placed with a hard link that fails if the target
%   exists (create-if-absent, so an existing file is never overwritten,
%   even by a writer that appears between the check and the placement). If
%   the second file can't be placed, the first is removed, so a plan file
%   never stands alone.
%
%   Name-value options: run_id (string, "" by default) copied into the
%   plan file.
%
%   files fields: plan, check (full paths).
%
%   Errors: retune:planCsv (not a .csv name, file exists, write failed).
%
%   Built-ins: writetable, compose ("%.17g"), tempname,
%   java.nio.file.Files.createLink (atomic create-if-absent; movefile and
%   Files.move with ATOMIC_MOVE can replace an existing target).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    s (1, 1) struct
    out_file (1, 1) string
    opts.run_id (1, 1) string = ""
end

[folder, base, ext] = fileparts(out_file);
if lower(ext) ~= ".csv"
    error("retune:planCsv", "out_file must end in .csv: %s", out_file);
end
if folder == ""
    folder = string(pwd);
end
plan_file = fullfile(folder, base + ext);
check_file = fullfile(folder, base + "_delta_f_check.csv");
for f = [plan_file, check_file]
    if isfile(f)
        error("retune:planCsv", "%s already exists; plan files are never overwritten.", f);
    end
end
if ~isfolder(folder)
    mkdir(folder);
end

P = s.radars;
P.moved = double(P.new_freq_mhz ~= P.current_freq_mhz);
P.moving = double(P.moving);
P.pass = double(P.pass);
P.all_pass = repmat(double(s.all_pass), height(P), 1);
P.run_id = repmat(opts.run_id, height(P), 1);
P = P(:, ["radar_id", "moving", "current_freq_mhz", "new_freq_mhz", "moved", "n_rows", "min_margin_mhz", ...
    "pass", "all_pass", "run_id"]);
C = s.rows;
C.pass = double(C.pass);
C.fixed_only = double(C.fixed_only);
C.same_radar = double(C.same_radar);

tmp_plan = write_temp(P, folder);
tmp_check = write_temp(C, folder);
cleanup = onCleanup(@() delete_if(tmp_plan, tmp_check)); %#ok<NASGU> temporary files go either way
place(tmp_plan, plan_file);
try
    place(tmp_check, check_file);
catch err
    delete(plan_file);                         % never leave a plan file without its check
    rethrow(err);
end
files = struct(plan=plan_file, check=check_file);
end

function tmp = write_temp(T, folder)
num = varfun(@isnumeric, T, OutputFormat="uniform");
for v = string(T.Properties.VariableNames(num))    % full precision; built-ins considered: writetable has no precision option
    T.(v) = compose("%.17g", T.(v));
end
tmp = tempname(folder) + ".csv";
writetable(T, tmp);
end

function place(tmp, f)
try
    java.nio.file.Files.createLink(java.io.File(char(f)).toPath(), java.io.File(char(tmp)).toPath());
catch err
    error("retune:planCsv", "Placing %s failed (it may already exist): %s", f, err.message);
end
end

function delete_if(varargin)
for k = 1:numel(varargin)
    if isfile(varargin{k})
        delete(varargin{k});
    end
end
end
