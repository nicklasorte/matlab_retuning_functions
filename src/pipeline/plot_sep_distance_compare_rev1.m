function [png_file, lines_xy] = plot_sep_distance_compare_rev1(app, S, png_file, opts)
%PLOT_SEP_DISTANCE_COMPARE_REV1 The table lines of every family pair on one figure (no scatter).
%   PLOT_SEP_DISTANCE_COMPARE_REV1(app, S, png_file) draws, from the summary
%   table of retune_sep_distance_rev1 (one row per family pair and bin:
%   tx_family, rx_family, bin_lo_km, bin_hi_km, rule_mhz), one step line
%   per family pair (its table, never rising with distance) and writes
%   png_file. Marked DRAFT//PRE-DECISIONAL. lines_xy returns each line's
%   data (cell, one [x y] per pair, in the order of first appearance in S)
%   so a test can check it against rule_mhz.
%
%   Name-value options: xmax_km (axis end; default the last finite bin
%   edge), source (source line), what (the table's statistic for the
%   title, for example "largest").
%   Built-ins: figure, theme, stairs, legend, exportgraphics.
arguments
    app
    S table
    png_file (1, 1) string
    opts.xmax_km (1, 1) double = NaN
    opts.source (1, 1) string = ""
    opts.what (1, 1) string = "table"
end
key = S.tx_family + " to " + S.rx_family;
pairs = unique(key, "stable");
xmax = opts.xmax_km;
if isnan(xmax)
    fin = S.bin_hi_km(isfinite(S.bin_hi_km));
    if isempty(fin)
        error("retune:sepDistancePlot", "no finite bin edge; give xmax_km.");
    end
    xmax = max(fin);
end
cols = [0.12 0.25 0.45; 0.85 0.51 0.17; 0.70 0.15 0.12; 0.36 0.61 0.84; 0.30 0.30 0.30; 0.45 0.65 0.30];
styles = ["-", "--", "-", "-.", ":", "--"];
f = figure(Visible="off", Units="inches", Position=[0 0 11 6.2], Color="w");
theme(f, "light");
c = onCleanup(@() close(f));
ax = axes(f);
hold(ax, "on");
lines_xy = cell(numel(pairs), 1);
top = 0;
for k = 1:numel(pairs)                          % one line per family pair (a handful)
    s = S(key == pairs(k), :);
    vis = s.bin_lo_km < xmax;
    y = s.rule_mhz(vis);
    lines_xy{k} = [[s.bin_lo_km(vis); xmax], [y; y(end)]];
    stairs(ax, lines_xy{k}(:, 1), lines_xy{k}(:, 2), LineWidth=2.2, Color=cols(1 + mod(k - 1, 6), :), ...
        LineStyle=styles(1 + mod(k - 1, 6)), DisplayName=pairs(k) + " (transmitter to receiver)");
    top = max(top, max(y));
end
xlim(ax, [0 xmax]);
ylim(ax, [0 max(5, 1.08 * top)]);
xlabel(ax, "Distance between the two radars (km)");
ylabel(ax, "Frequency separation needed (MHz)");
legend(ax, Location="northeast", Box="off", Interpreter="none");
grid(ax, "on");
title(ax, sprintf("Separation needed falls with distance for every pair of radar types (%s by bin, never rising)", opts.what), ...
    FontWeight="bold", FontSize=12, Interpreter="none");
src = opts.source;
if src == ""
    src = "Source: link budget evaluated pairs; each line is one family pair's table.";
end
subtitle(ax, src + "   DRAFT//PRE-DECISIONAL", FontSize=8, Interpreter="none");
exportgraphics(f, png_file, Resolution=200);
retune_say_rev1(app, "wrote " + png_file);
end
