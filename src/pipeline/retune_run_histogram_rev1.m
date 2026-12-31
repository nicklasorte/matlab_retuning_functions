function png = retune_run_histogram_rev1(app, opts)
%retune_run_histogram_rev1  Save the standard histogram of a CP-SAT run beside its plan.
%
%   png = retune_run_histogram_rev1(app, run_dir=, cpsat=) draws
%   run_dir/plan_<run>.csv with plot_plan_bands_rev1 and saves
%   run_dir/plan_histogram_<run>.png. The bands come from the run's CP-SAT
%   settings (cpsat: the struct from read_cpsat_settings_rev1): the band to
%   clear is core_band_mhz, the first key number counts ATC below the first
%   guard band threshold (nc_guard_thresholds_mhz, else avoid_below_mhz),
%   and the second counts NEXRAD above nc_keep_at_or_below_mhz (else
%   nexrad_soft_top_mhz). The frequency axis covers every band in the
%   settings and every frequency of the plan, and 100 MHz above the second
%   key number's edge, in 10 MHz steps.
%
%   Name-value arguments: name (plan name for the subhead, ""), split
%   ("label=type|type": ATC radar types drawn as their own group; "" for
%   none), force (false: keep a PNG that is already there).
%
%   Errors: retune:runHistogram (no plan file, a badly formed split), and
%   those of plot_plan_bands_rev1.
%
%   Built-ins: readtable, split.
arguments
    app
    opts.run_dir (1, 1) string
    opts.cpsat (1, 1) struct
    opts.name (1, 1) string = ""
    opts.split (1, 1) string = ""
    opts.force (1, 1) logical = false
end
[~, a, b] = fileparts(opts.run_dir);
rid = a + b;
plan_csv = fullfile(opts.run_dir, "plan_" + rid + ".csv");
png = fullfile(opts.run_dir, "plan_histogram_" + rid + ".png");
if ~isfile(plan_csv)
    error("retune:runHistogram", "No plan file %s.", plan_csv);
end
if isfile(png) && ~opts.force
    return
end
extra = {};
if opts.split ~= ""
    [label, types] = split_histogram_group_rev1(app, opts.split);
    extra = {"split_types", types, "split_label", label};
end
c = opts.cpsat;
near = c.avoid_below_mhz;
if isfield(c, "nc_guard_thresholds_mhz"), near = c.nc_guard_thresholds_mhz(1); end
top = c.nexrad_soft_top_mhz;
if isfield(c, "nc_keep_at_or_below_mhz"), top = c.nc_keep_at_or_below_mhz; end
P = readtable(plan_csv, TextType="string", Delimiter=",");
f = [P.current_freq_mhz; P.new_freq_mhz; c.core_band_mhz(:); c.atc_band_mhz(:); c.nexrad_band_mhz(:)];
if isfield(c, "nc_nexrad_band_mhz"), f = [f; c.nc_nexrad_band_mhz(:)]; end
axis_mhz = [10 * floor(min(f) / 10), 10 * ceil(max(f) / 10)];
axis_mhz(2) = max(axis_mhz(2), top + 100);      % room above the top edge, and the same axis in every scenario
if any(P.new_freq_mhz >= axis_mhz(2) | P.current_freq_mhz >= axis_mhz(2))
    axis_mhz(2) = axis_mhz(2) + 10;      % a radar on the last edge gets its own bar
end
plot_plan_bands_rev1(app, plan_csv, png, extra{:}, clear_mhz=c.core_band_mhz(:)', near_mhz=near, top_mhz=top, axis_mhz=axis_mhz, ...
    atc_family=c.atc_family, nexrad_family=c.nexrad_family, name=opts.name);
end
