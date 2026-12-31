function s = plot_plan_bands_rev1(app, plan_csv, out_png, opts)
%plot_plan_bands_rev1  Standard histogram of a plan: radars per 10 MHz, today and after, saved as a PNG.
%
%   s = plot_plan_bands_rev1(app, plan_csv, out_png, clear_mhz=[lo hi],
%   near_mhz=edge, top_mhz=edge, axis_mhz=[lo hi], atc_family=name,
%   nexrad_family=name) reads a CP-SAT plan (plan_<run>.csv: radar_id,
%   radar_group, family, radar_type, current_freq_mhz, new_freq_mhz,
%   released) and draws two stacked histograms, today on top and after the
%   plan below. The headline and the labels give the plan's two key
%   numbers: ATC below near_mhz and NEXRAD above top_mhz. The band to clear
%   (clear_mhz) is shaded, with the radars still in it. Nick, December 31,
%   2026: "Make this histogram format as the default and show it after each
%   scenario."
%
%   One count per record in use: a radar with two frequencies counts twice
%   in the bars and once, at its lower one, in the key numbers. A record
%   that the plan released is drawn today and not after.
%
%   Name-value arguments (the study's values come from its settings):
%     clear_mhz, near_mhz, top_mhz, axis_mhz, atc_family, nexrad_family
%                   required
%     split_types   ATC radar types drawn as their own group (none)
%     split_label   that group's legend name ("Other ATC")
%     name          plan name, first in the subhead ("")
%     bin_mhz       bin width (10)
%     resolution    PNG resolution in dpi (200)
%
%   s fields: edges_mhz, today and after (bins-by-3: ATC, split ATC,
%   NEXRAD), atc_left and nexrad_left (radars that end below the top of
%   clear_mhz), atc_near (ATC radars from there to below near_mhz),
%   nexrad_over, could_keep_two and
%   without_two (ATC radars with two or more records in the plan, and those
%   of them that end with one; shown when there are any), headline.
%
%   Errors: retune:planBands (a missing argument or column, a family that is
%   neither, a frequency outside axis_mhz, a record in use with no
%   frequency).
%
%   Built-ins: histcounts (bins), bar with "stacked" (histogram can't stack
%   groups), xregion, tiledlayout, theme, exportgraphics.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    plan_csv (1, 1) string
    out_png (1, 1) string
    opts.clear_mhz (1, 2) double
    opts.near_mhz (1, 1) double
    opts.top_mhz (1, 1) double
    opts.axis_mhz (1, 2) double
    opts.atc_family (1, 1) string
    opts.nexrad_family (1, 1) string
    opts.split_types (1, :) string = string.empty(1, 0)
    opts.split_label (1, 1) string = "Other ATC"
    opts.name (1, 1) string = ""
    opts.bin_mhz (1, 1) double {mustBePositive} = 10
    opts.resolution (1, 1) double {mustBePositive} = 200
end
need = ["clear_mhz", "near_mhz", "top_mhz", "axis_mhz", "atc_family", "nexrad_family"];
miss = need(~isfield(opts, need));
if ~isempty(miss)
    error("retune:planBands", "Name-value arguments needed: %s.", strjoin(miss, ", "));
end
P = readtable(plan_csv, TextType="string", Delimiter=",");
cols = ["radar_id", "radar_group", "family", "radar_type", "current_freq_mhz", "new_freq_mhz", "released"];
miss = setdiff(cols, string(P.Properties.VariableNames), "stable");
if ~isempty(miss)
    error("retune:planBands", "%s has no column %s.", plan_csv, strjoin(miss, ", "));
end
atc = P.family == opts.atc_family;
nex = P.family == opts.nexrad_family;
if any(~atc & ~nex)
    error("retune:planBands", "%d records are neither %s nor %s.", nnz(~atc & ~nex), opts.atc_family, opts.nexrad_family);
end
used = P.released ~= 1;
f0 = P.current_freq_mhz;
f1 = P.new_freq_mhz;
stay = isnan(f1);
f1(stay) = f0(stay);
bad = @(f) nnz(~(f >= opts.axis_mhz(1) & f < opts.axis_mhz(2)));     % also counts NaN
if bad(f0) > 0 || bad(f1(used)) > 0
    error("retune:planBands", "%d frequencies are missing or outside %g-%g MHz.", bad(f0) + bad(f1(used)), opts.axis_mhz(1), opts.axis_mhz(2));
end

group = ones(height(P), 1);
group(atc & ismember(P.radar_type, opts.split_types)) = 2;
group(nex) = 3;
edges = opts.axis_mhz(1):opts.bin_mhz:opts.axis_mhz(2);
count3 = @(f, keep) [histcounts(f(keep & group == 1), edges); histcounts(f(keep & group == 2), edges); histcounts(f(keep & group == 3), edges)]';
today = count3(f0, true(size(f0)));
after = count3(f1, used);

% Key numbers count radars: a radar at its lowest frequency in use.
low = @(k) groupsummary(f1(k), P.radar_group(k), "min");
a = low(used & atc);
x = low(used & nex);
hi = opts.clear_mhz(2);
s = struct(edges_mhz=edges, today=today, after=after, atc_left=nnz(a < hi), nexrad_left=nnz(x < hi), ...
    atc_near=nnz(a >= hi & a < opts.near_mhz), nexrad_over=nnz(f1(used & nex) > opts.top_mhz), could_keep_two=0, without_two=0, headline="");
n_rec = groupsummary(ones(nnz(atc), 1), P.radar_group(atc), "sum");
n_use = groupsummary(double(used(atc)), P.radar_group(atc), "sum");
s.could_keep_two = nnz(n_rec > 1);
s.without_two = nnz(n_rec > 1 & n_use < 2);
more = "";
if s.atc_left > 0, more = " more"; end
over = s.nexrad_over + " NEXRAD above " + opts.top_mhz + " MHz";
if s.atc_left == 0
    s.headline = s.atc_near + " ATC below " + opts.near_mhz + " MHz, " + over;
else
    s.headline = s.atc_left + " ATC stay in " + opts.clear_mhz(1) + "-" + hi + " MHz, " + s.atc_near + " more below " + opts.near_mhz + "; " + over;
end

if s.could_keep_two > 0
    s.headline = s.headline + "; " + s.without_two + " ATC without a second frequency";
end

% ---- Draw ------------------------------------------------------------------
two = numel(unique(P.radar_group)) < height(P);
unit = "radars";
if two, unit = "frequencies"; end
color = [0.118 0.247 0.451; 0.357 0.608 0.835; 0.851 0.510 0.169];      % ATC, split ATC, NEXRAD
red = [0.702 0.149 0.118];
fig = figure(Visible="off", Units="pixels", Position=[100 100 1400 860]);
cleanup = onCleanup(@() close(fig));
theme(fig, "light");                 % R2025 figures follow the desktop theme; a saved figure is always light
tl = tiledlayout(fig, 2, 1, TileSpacing="compact", Padding="compact");
lead = opts.name;
if lead ~= "", lead = lead + ". "; end
title(tl, s.headline, FontWeight="bold", FontSize=17, Interpreter="none");
subtitle(tl, lead + "Number of " + unit + " per " + opts.bin_mhz + " MHz, today (top) and after the plan (bottom)", FontSize=12, Interpreter="none");
centers = edges(1:end-1) + opts.bin_mhz / 2;
names = ["ATC", opts.split_label, opts.nexrad_family];
show = [true, any(group == 2), true];
panel = ["Today", "After the plan"];
data = {today, after};
for k = 1:2
    ax = nexttile(tl);
    b = bar(ax, centers, data{k}, 0.9, "stacked", EdgeColor="none");
    for g = 1:3, b(g).FaceColor = color(g, :); end
    xlim(ax, opts.axis_mhz);
    tall = max(8, max(sum(data{k}, 2)));
    ymax = [1.2 1.5] * tall;             % the lower panel keeps room for the labels above every bar
    ymax = ymax(k);
    ylim(ax, [0 ymax]);
    xregion(ax, opts.clear_mhz(1), hi, FaceColor=red, FaceAlpha=0.07);
    box(ax, "off");
    ax.FontSize = 11;
    ylabel(ax, upper(extractBefore(unit, 2)) + extractAfter(unit, 1));
    title(ax, panel(k), FontSize=13);
    ax.TitleHorizontalAlignment = "left";
    if k == 1
        legend(ax, b(show), names(show), Location="northeast", Box="off");
    end
end
if s.atc_left + s.nexrad_left == 0
    inside = ["Empty after"; "the plan"];
else
    inside = ["Still here:"; s.atc_left + " ATC, " + s.nexrad_left + " NEXRAD"];
end
y = 1.27 * tall;
text(ax, mean(opts.clear_mhz), y, inside, HorizontalAlignment="center", FontWeight="bold", FontSize=13, Color=red);
text(ax, hi + 3, y, [s.atc_near + more + " ATC"; "below " + opts.near_mhz + " MHz"], FontWeight="bold", FontSize=13, Color=color(1, :));
[~, j] = max(centers > hi);
line(ax, centers([j j]), [sum(after(j, :)) + 0.01*ymax, 1.13*tall], Color=[0.13 0.13 0.13], LineWidth=0.7, HandleVisibility="off");
text(ax, mean([opts.top_mhz, opts.axis_mhz(2)]), y, [string(s.nexrad_over) + " NEXRAD"; "above " + opts.top_mhz + " MHz"], ...
    HorizontalAlignment="center", FontWeight="bold", FontSize=13, Color=color(3, :));
if s.could_keep_two > 0
    text(ax, mean([opts.top_mhz, opts.axis_mhz(2)]), 0.85 * tall, [s.without_two + " of " + s.could_keep_two + " ATC without"; "a second frequency"], ...
        HorizontalAlignment="center", FontWeight="bold", FontSize=13, Color=color(1, :));
end
xlabel(tl, ["Frequency (MHz); each bar covers " + opts.bin_mhz + " MHz from its left edge"; "DRAFT//PRE-DECISIONAL"], FontSize=11);
exportgraphics(fig, out_png, Resolution=opts.resolution);
end
