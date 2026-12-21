function [png_file, line_xy] = plot_separation_by_distance_rev1(app, P, T, png_file, opts)
%PLOT_SEPARATION_BY_DISTANCE_REV1 Scatter of separation against distance, with the binned table.
%   PLOT_SEPARATION_BY_DISTANCE_REV1(app, P, T, png_file) draws, from the
%   outputs of separation_by_distance_rev1:
%     left   every pair as a dot, distance (km) against separation (MHz):
%            pairs at 0 MHz in light gray, above 0 MHz in dark blue,
%            unsolvable pairs as red crosses at their counted value; the
%            bin percentile as red dots and the never-rising table
%            (rule_mhz) as a red step line, each step spanning its bin
%     right  the table: distance bin, pairs, pairs above 0 MHz, the bin
%            percentile and the table value
%   and writes png_file. Marked DRAFT//PRE-DECISIONAL. line_xy returns the
%   step line's data (x, y) so a test can check it against rule_mhz. With
%   pct = 100 the labels say "largest" instead of a percentile.
%
%   Name-value options: label (title lead), source (source line),
%   xmax_km (axis end; default the last finite bin edge).
%   Built-ins: figure, theme, tiledlayout, scatter, stairs, text,
%   exportgraphics. app: [] for headless runs.
arguments
    app
    P table
    T table
    png_file (1, 1) string
    opts.label (1, 1) string = ""
    opts.source (1, 1) string = ""
    opts.xmax_km (1, 1) double = NaN
end
ud = T.Properties.UserData;
pct = ud.pct;
if pct == 100
    pname = "Largest";                          % Nick, December 21, 2026: show the 100th percentile only
else
    pname = sprintf("%gth percentile", pct);
end
xmax = opts.xmax_km;
if isnan(xmax)
    fin = T.bin_hi_km(isfinite(T.bin_hi_km));
    xmax = max([fin; T.bin_lo_km(end)]);
end
red = [0.70 0.15 0.12];
blue = [0.12 0.25 0.45];

f = figure(Visible="off", Units="inches", Position=[0 0 13.5 6.4], Color="w");
theme(f, "light");                              % a desktop in dark mode would draw a dark figure
c = onCleanup(@() close(f));
tl = tiledlayout(f, 1, 3, TileSpacing="compact", Padding="compact");
ax = nexttile(tl, [1 2]);
hold(ax, "on");
z = P.sep_mhz == 0;
u = P.unsolvable;
scatter(ax, P.distance_km(z), P.sep_mhz(z), 6, [0.80 0.80 0.80], "filled", DisplayName=sprintf("0 MHz (%s pairs)", commas(nnz(z))));
scatter(ax, P.distance_km(~z & ~u), P.sep_mhz(~z & ~u), 10, blue, "filled", MarkerFaceAlpha=0.5, ...
    DisplayName=sprintf("Above 0 MHz (%s pairs)", commas(nnz(~z & ~u))));
if any(u)
    scatter(ax, P.distance_km(u), P.sep_mhz(u), 22, red, "x", LineWidth=1, ...
        DisplayName=sprintf("Unsolvable, counted at %g MHz (%s pairs)", ud.unsolvable_mhz, commas(nnz(u))));
end
lo = T.bin_lo_km;
hi = min(T.bin_hi_km, xmax);
vis = lo < xmax;                                % bins that start inside the axis
ok = T.n_pairs > 0 & vis;
if ~any(vis) || ~any(P.distance_km <= xmax)
    error("retune:sepDistancePlot", "no bin or pair within the axis (xmax_km = %g).", xmax);
end
scatter(ax, (lo(ok) + hi(ok)) / 2, T.p_all_mhz(ok), 36, red, "filled", DisplayName=pname + " in the bin");
sy = T.rule_mhz(vis);
line_xy = [[lo(vis); xmax], [sy; sy(end)]];
stairs(ax, line_xy(:, 1), line_xy(:, 2), Color=red, LineWidth=2, DisplayName="Table: never rises with distance");
xlim(ax, [0 xmax]);
ylim(ax, [0 max([5; 1.1 * P.sep_mhz(P.distance_km <= xmax)])]);
xlabel(ax, "Distance between the two radars (km)");
ylabel(ax, "Frequency separation needed (MHz)");
legend(ax, Location="northeast", Box="off", Interpreter="none");
grid(ax, "on");

% The table, drawn as text (one text call per column) so it exports with the figure.
at = nexttile(tl);
axis(at, "off");
nb = height(T);
y0 = 0.97;
dy = min(0.055, 0.9 / (nb + 1));
ys = y0 - (1:nb)' * dy;
xs = [0 0.36 0.56 0.74 0.88];
short = sprintf("P%g", pct);
if pct == 100
    short = "Max";
end
hdr = ["Distance (km)", "Pairs", "> 0 MHz", short, "Table"];
text(at, xs, repmat(y0, 1, 5), hdr, FontWeight="bold", FontSize=9, VerticalAlignment="top");
binlab = compose("%g to %g", T.bin_lo_km, T.bin_hi_km);
binlab(~isfinite(T.bin_hi_km)) = compose("%g and up", T.bin_lo_km(~isfinite(T.bin_hi_km)));
cols = {binlab, commas(T.n_pairs), commas(T.n_need), num(T.p_all_mhz), num(T.rule_mhz)};
for j = 1:4                                     % five columns: a text call each
    text(at, repmat(xs(j), nb, 1), ys, cols{j}, FontSize=9, VerticalAlignment="top", Color=[0.15 0.15 0.15]);
end
text(at, repmat(xs(5), nb, 1), ys, cols{5}, FontSize=9, VerticalAlignment="top", Color=red, FontWeight="bold");
far = nnz(P.distance_km > xmax);
note = [short + " and Table in MHz. Table: the bin " + lower(pname) + ",", "raised where a farther bin is higher, so it", "never rises with distance. Bins with few", "pairs rest on few radars."];
if far > 0
    note = [note, sprintf("%s pairs beyond %g km are not drawn;", commas(far), xmax), "they are in the last row."];
end
text(at, 0, y0 - (nb + 1.3) * dy, note, FontSize=8, Color=[0.4 0.4 0.4], VerticalAlignment="top");

lead = opts.label;
if lead == ""
    lead = ud.tx_family + " to " + ud.rx_family;
end
first = find(T.n_pairs > 0, 1);
zero_k = find(T.rule_mhz == 0 & (1:nb)' >= first, 1);
what = "the table separation (" + lower(pname) + " by bin)";
if all(T.rule_mhz == 0)
    head = sprintf("%s: no pair needs separation", lead);
elseif isempty(zero_k)
    head = sprintf("%s: %s falls from %s MHz (%s km) to %s MHz", lead, what, ...
        num(T.rule_mhz(first)), binlab(first), num(T.rule_mhz(end)));
else
    head = sprintf("%s: %s falls from %s MHz (%s km) to 0 MHz from %g km", lead, what, ...
        num(T.rule_mhz(first)), binlab(first), T.bin_lo_km(zero_k));
end
title(tl, head, FontWeight="bold", FontSize=13, Interpreter="none");
src = opts.source;
if src == ""
    src = sprintf("Source: link budget evaluated pairs (%s), every directed record pair, single-entry.", ud.column);
end
subtitle(tl, src + "   DRAFT//PRE-DECISIONAL", FontSize=8, Interpreter="none");
exportgraphics(f, png_file, Resolution=200);
retune_say_rev1(app, "wrote " + png_file);
end


function s = num(x)
% "-" for a missing value, otherwise %g.
s = compose("%g", x);
s(isnan(x)) = "-";
end


function s = commas(n)
% Thousands separators (sprintf has none): insert commas on the digits.
s = string(regexprep(compose("%d", n), "(\d)(?=(\d{3})+$)", "$1,"));
end
