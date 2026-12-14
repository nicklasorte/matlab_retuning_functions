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
%   Each file is written to a temporary name in the same folder and moved
%   into place atomically, so a reader never sees a partial file. An
%   existing file is never overwritten.
%
%   Name-value options: run_id (string, "" by default) copied into the
%   plan file.
%
%   files fields: plan, check (full paths).
%
%   Errors: retune:planCsv (not a .csv name, file exists, write failed).
%
%   Built-ins: writetable, tempname, java.nio.file.Files.move with
%   ATOMIC_MOVE (MATLAB movefile isn't atomic).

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

write_atomic(P, plan_file);
write_atomic(C, check_file);
files = struct(plan=plan_file, check=check_file);
end

function write_atomic(T, f)
[folder, ~] = fileparts(f);
tmp = tempname(folder) + ".csv";
try
    writetable(T, tmp);
    opt = javaArray("java.nio.file.CopyOption", 1);
    opt(1) = java.nio.file.StandardCopyOption.ATOMIC_MOVE;
    java.nio.file.Files.move(java.io.File(char(tmp)).toPath(), java.io.File(char(f)).toPath(), opt);
catch err
    if isfile(tmp)
        delete(tmp);
    end
    error("retune:planCsv", "Writing %s failed: %s", f, err.message);
end
end
