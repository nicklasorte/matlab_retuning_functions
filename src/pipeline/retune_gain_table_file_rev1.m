function file = retune_gain_table_file_rev1(cache_dir, mag_commit, type, pattern, el_grid_deg)
%retune_gain_table_file_rev1  Cache file name of a gain table: type plus a hash of its inputs.
%
%   Built-ins: stage_hash_rev1 (matlab_retuning_linkbudget) hashes the
%   inputs; lower and replace make the type part of the name.

arguments
    cache_dir (1, 1) string
    mag_commit (1, 1) string
    type (1, 1) string
    pattern (1, 1) string
    el_grid_deg (1, :) double
end

key = stage_hash_rev1(mag_commit, type, pattern, el_grid_deg);
file = fullfile(cache_dir, "gain_table_" + lower(replace(type, "-", "")) + "_" + extractBefore(key, 13) + ".mat");
end
