function out_csv = retune_step1_clean_gmf_rev1(app, env, opts)
%retune_step1_clean_gmf_rev1  Step 1: clean the GMF Excel pull into a radar record CSV.
%
%   out_csv = retune_step1_clean_gmf_rev1(app, env, gmf_xlsx=...,
%   equip_map=..., out_folder=..., run_id=..., exclusion_csv=...,
%   shared_csv=...) calls run_inventory_rev1 (matlab_retuning_linkbudget)
%   and writes clean_gmf_<run_id>.csv, clean_gmf_sites_<run_id>.csv, and a
%   site map. If it stops with retune:siteConflicts, pick the records to
%   keep in the clean_gmf_conflicts_<run_id>.csv it wrote, list the others
%   in the exclusion CSV (or the location in the shared-locations CSV),
%   and run again.
%
%   max_ant_height_m, merge_half_mhz_pairs, near_agency_km,
%   near_all_agencies (optional):
%   step 1 rules (run_inventory_rev1); Inf, false, and 0 leave the output
%   as before.
%
%   height_override_csv (optional): GMF antenna heights to replace
%   (gmf_serial, ant_height_m, reason, source; apply_height_overrides_rev1
%   in matlab_retuning_linkbudget). "" uses the GMF heights.
%
%   replace_from, replace_to (optional): records of type replace_from(k)
%   are modeled as type replace_to(k) (relabel_radar_types_rev1; the GMF
%   type stays in gmf_radar_type).
%
%   env: allowed_root (outputs must be under it: the rev folder).
%
%   Built-ins: none beyond the called functions.

arguments (Input)
    app
    env (1, 1) struct
    opts.gmf_xlsx (1, 1) string
    opts.equip_map (1, 1) string
    opts.out_folder (1, 1) string
    opts.run_id (1, 1) string
    opts.exclusion_csv (1, 1) string
    opts.shared_csv (1, 1) string
    opts.replace_from (:, 1) string = strings(0, 1)
    opts.replace_to (:, 1) string = strings(0, 1)
    opts.height_override_csv (1, 1) string = ""
    opts.max_ant_height_m (1, 1) double = Inf
    opts.merge_half_mhz_pairs (1, 1) logical = false
    opts.near_agency_km (1, 1) double = 0
    opts.near_all_agencies (1, 1) logical = false
    opts.merge_pair_mhz (1, 1) double = 0
    opts.merge_pair_types (1, :) string = string.empty
end
arguments (Output)
    out_csv {mustBeText, mustBeNonempty, mustBeFile}    % the files this step wrote
end

args = {"exclusion_csv", opts.exclusion_csv, "shared_locations_csv", opts.shared_csv};
if strlength(opts.height_override_csv) > 0
    args = [args, {"height_override_csv", opts.height_override_csv}];
end
if isfinite(opts.max_ant_height_m)
    args = [args, {"max_ant_height_m", opts.max_ant_height_m}];
end
if opts.merge_half_mhz_pairs
    args = [args, {"merge_half_mhz_pairs", true}];
end
if opts.near_agency_km > 0
    args = [args, {"near_agency_km", opts.near_agency_km}];
end
if opts.near_all_agencies
    args = [args, {"near_all_agencies", true}];
end
if opts.merge_pair_mhz > 0
    args = [args, {"merge_pair_mhz", opts.merge_pair_mhz, "merge_pair_types", opts.merge_pair_types}];
end
[radars, sites, out_csv] = run_inventory_rev1(app, opts.gmf_xlsx, opts.equip_map, opts.out_folder, ...
    "run_id", opts.run_id, "allowed_root", env.allowed_root, args{:});
relabel_radar_types_rev1(app, out_csv(1), opts.equip_map, opts.replace_from, opts.replace_to);
map_png = fullfile(opts.out_folder, "clean_gmf_sites_map_" + opts.run_id + ".png");
plot_radar_sites_conus_rev1(app, sites, map_png, title_text="Step 1 radar sites (" + opts.run_id + "), lower 48 states");
out_csv = [out_csv; map_png];
retune_say_rev1(app, sprintf("Step 1: %d records at %d sites", height(radars), height(sites)));
end
