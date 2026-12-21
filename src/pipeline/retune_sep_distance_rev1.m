function S = retune_sep_distance_rev1(app, eval_csv, clean_csv, out_folder, run_id, opts)
%RETUNE_SEP_DISTANCE_REV1 Pipeline stage: separation against distance after the link budget.
%   S = RETUNE_SEP_DISTANCE_REV1(app, eval_csv, clean_csv, out_folder,
%   run_id, Name=Value) runs separation_by_distance_rev1 on the link
%   budget's evaluated pairs (eval_csv, stage 2d) and the step 1 records
%   (clean_csv) for each transmitter>receiver family pair, and writes in
%   out_folder:
%     sep_distance_<tx>_to_<rx>_<run_id>.csv   the binned table
%     sep_distance_<tx>_to_<rx>_<run_id>.png   scatter and table (figures)
%     sep_distance_summary_<run_id>.csv        every table, one row per
%                                              pair and bin (returned as S)
%     sep_distance_compare_<run_id>.png        every pair's table line on
%                                              one figure, no scatter (figures)
%   With a margin (margin_mhz > 0) it also writes the same summary and
%   comparison figure without the margin pairs (Nick, December 21, 2026:
%   "Make another figure like figure 4 with no 1mhz margin"):
%     sep_distance_summary_nomargin_<run_id>.csv
%     sep_distance_compare_nomargin_<run_id>.png
%   The evaluated file is read once for every pair. A family pair with no
%   pairs (a run on a few states) is skipped with a progress line.
%
%   Name-value options (all required except figures; the pipeline takes
%   them from the pipeline settings sep_distance_*):
%     tx_family, rx_family  string vectors, one entry per pair
%     bin_km, max_km        bin width and last finite edge: edges
%                           0:bin_km:max_km, then max_km to Inf
%     pct                   percentile
%     ceiling_mhz           cap on every separation (Inf: none)
%     unsolvable_mhz        separation counted for an unsolvable pair
%     figures               write the PNGs (true)
%     margin_eval, margin_mhz  the margin pairs (separation_by_distance_rev1;
%                           none: "" and 0)
%
%   Errors: those of separation_by_distance_rev1 (retune:*).
%   Built-ins: mkdir, writetable, vertcat.
arguments
    app
    eval_csv (1, 1) string {mustBeFile}
    clean_csv (1, 1) string {mustBeFile}
    out_folder (1, 1) string
    run_id (1, 1) string
    opts.tx_family (:, 1) string
    opts.rx_family (:, 1) string
    opts.bin_km (1, 1) double {mustBePositive}
    opts.max_km (1, 1) double {mustBePositive, mustBeFinite}
    opts.pct (1, 1) double {mustBeInRange(opts.pct, 0, 100)}
    opts.ceiling_mhz (1, 1) double {mustBePositive}
    opts.unsolvable_mhz (1, 1) double {mustBePositive, mustBeFinite}
    opts.figures (1, 1) logical = true
    opts.margin_eval (1, 1) string = ""
    opts.margin_mhz (1, 1) double {mustBeNonnegative, mustBeFinite} = 0
end
if numel(opts.tx_family) ~= numel(opts.rx_family) || isempty(opts.tx_family)
    error("retune:sepDistance", "tx_family and rx_family must list the same pairs (at least one).");
end
if ~isfolder(out_folder)
    mkdir(out_folder);
end
edges = [0:opts.bin_km:opts.max_km, Inf];
if edges(end - 1) ~= opts.max_km
    error("retune:sepDistance", "max_km (%g) must be a multiple of bin_km (%g).", opts.max_km, opts.bin_km);
end
E = sep_distance_read_pairs_rev1(eval_csv);
M = "";
if opts.margin_mhz > 0
    M = sep_distance_read_pairs_rev1(opts.margin_eval);     % read once for every pair
end
parts = cell(numel(opts.tx_family), 1);
parts0 = parts;                                 % the same tables without the margin
for k = 1:numel(opts.tx_family)                 % one pass per family pair (a handful); each pass is vectorized
    try
        [T, P] = separation_by_distance_rev1(app, E, clean_csv, tx_family=opts.tx_family(k), rx_family=opts.rx_family(k), ...
            edges_km=edges, pct=opts.pct, ceiling_mhz=opts.ceiling_mhz, unsolvable_mhz=opts.unsolvable_mhz, ...
            margin_eval=M, margin_mhz=opts.margin_mhz);
    catch err
        if err.identifier ~= "retune:noPairs"
            rethrow(err);
        end
        % A run on a few states may have no pair of a family pair: say so,
        % write nothing for it, go on (every other error stops the run).
        retune_say_rev1(app, "sep_distance: no " + opts.tx_family(k) + " to " + opts.rx_family(k) + " pairs; skipped");
        continue
    end
    name = "sep_distance_" + lower(opts.tx_family(k) + "_to_" + opts.rx_family(k)) + "_" + run_id;
    writetable(T, fullfile(out_folder, name + ".csv"));
    if opts.figures
        plot_separation_by_distance_rev1(app, P, T, fullfile(out_folder, name + ".png"), ...
            label=opts.tx_family(k) + " to " + opts.rx_family(k) + " (transmitter to receiver)", ...
            source=sprintf("Source: link budget %s, calculated separation (no cap from today's frequencies), capped at %g MHz; unsolvable pairs at %g MHz; margin %g MHz; single-entry.", ...
            run_id, opts.ceiling_mhz, T.Properties.UserData.unsolvable_mhz, opts.margin_mhz));
    end
    parts{k} = add_family(T, opts.tx_family(k), opts.rx_family(k));
    if opts.margin_mhz > 0
        T0 = separation_by_distance_rev1(app, E, clean_csv, tx_family=opts.tx_family(k), rx_family=opts.rx_family(k), ...
            edges_km=edges, pct=opts.pct, ceiling_mhz=opts.ceiling_mhz, unsolvable_mhz=opts.unsolvable_mhz);
        parts0{k} = add_family(T0, opts.tx_family(k), opts.rx_family(k));
    end
end
S = vertcat(parts{:});
if isempty(S)
    error("retune:sepDistance", "no family pair in %s has any pair.", eval_csv);
end
if opts.figures
    % Every pair's table line on one figure, no scatter (Nick, December 21, 2026).
    if opts.pct == 100
        what = "largest";
    else
        what = sprintf("%gth percentile", opts.pct);
    end
    plot_sep_distance_compare_rev1(app, S, fullfile(out_folder, "sep_distance_compare_" + run_id + ".png"), what=what);
end
writetable(S, fullfile(out_folder, "sep_distance_summary_" + run_id + ".csv"));
if opts.margin_mhz > 0
    S0 = vertcat(parts0{:});
    writetable(S0, fullfile(out_folder, "sep_distance_summary_nomargin_" + run_id + ".csv"));
    if opts.figures
        plot_sep_distance_compare_rev1(app, S0, fullfile(out_folder, "sep_distance_compare_nomargin_" + run_id + ".png"), ...
            what=what, note=sprintf("no %g MHz margin", opts.margin_mhz));
    end
end
end

function T = add_family(T, tx, rx)
% Family columns first, for the summary.
T.tx_family = repmat(tx, height(T), 1);
T.rx_family = repmat(rx, height(T), 1);
T = movevars(T, ["tx_family", "rx_family"], Before=1);
end
