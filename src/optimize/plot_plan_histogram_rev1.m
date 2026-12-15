function s = plot_plan_histogram_rev1(app, step1_csv, step2_csv, out_png, opts)
%plot_plan_histogram_rev1  Histogram of a plan's final frequency assignments, saved as a PNG.
%
%   s = plot_plan_histogram_rev1(app, step1_csv, step2_csv, out_png,
%   axis_mhz=[lo hi], split_mhz=edge) reads
%   a staged plan (plan_<run>_step1.csv and _step2.csv from
%   write_plan_csv_rev1) and plots how many records end on each frequency,
%   stacked in three groups (Nick, December 15, 2026):
%     red   stayed in the band below split_mhz (today's frequency kept,
%           below 2800 MHz)
%     gray  at or above split_mhz and didn't move
%     blue  moved (final frequency differs from today's)
%   A record's frequency today is current_freq_mhz in the step 1 file; its
%   final frequency is new_freq_mhz in the step 2 file. One count per
%   record (frequency assignment), so a two-frequency radar counts twice.
%   The figure is marked DRAFT//PRE-DECISIONAL and saved with
%   exportgraphics; it doesn't open a window.
%
%   Name-value arguments (the study's bands come from its settings; the
%   pipeline passes the step phases' lowest and highest band edges and the
%   top of the band being cleared):
%     axis_mhz   x-axis range, required (2700-3100 MHz in the retune)
%     split_mhz  band edge between "stayed low" and "stayed high",
%                required (2800 MHz in the retune)
%     bin_mhz    bin width (5)
%     title      plot title ("" for "Frequency assignments after the plan")
%     resolution PNG resolution in dpi (200)
%
%   s fields: edges_mhz (bin edges), counts (bins-by-3: stayed low, stayed
%   high, moved), n_stayed_low, n_stayed_high, n_moved, n_records.
%
%   Errors: retune:planHistogram (the two files list different records, a
%   final frequency outside axis_mhz).
%
%   Built-ins: histcounts (bins), bar with "stacked" (histogram can't
%   stack groups), theme, exportgraphics.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    step1_csv (1, 1) string
    step2_csv (1, 1) string
    out_png (1, 1) string
    opts.axis_mhz (1, 2) double
    opts.split_mhz (1, 1) double
    opts.bin_mhz (1, 1) double {mustBePositive} = 5
    opts.title (1, 1) string = ""
    opts.resolution (1, 1) double {mustBePositive} = 200
end

P1 = readtable(step1_csv, TextType="string", Delimiter=",");
P2 = readtable(step2_csv, TextType="string", Delimiter=",");
[ok, k] = ismember(P1.radar_id, P2.radar_id);
if ~all(ok) || height(P1) ~= height(P2)
    error("retune:planHistogram", "The step 1 and step 2 plans list different records.");
end
f0 = P1.current_freq_mhz;
f = P2.new_freq_mhz(k);
if any(f < opts.axis_mhz(1) | f > opts.axis_mhz(2))
    error("retune:planHistogram", "%d final frequencies are outside %g-%g MHz.", ...
        sum(f < opts.axis_mhz(1) | f > opts.axis_mhz(2)), opts.axis_mhz(1), opts.axis_mhz(2));
end
moved = f ~= f0;
group = 3 * ones(size(f));
group(~moved & f < opts.split_mhz) = 1;
group(~moved & f >= opts.split_mhz) = 2;

edges = opts.axis_mhz(1):opts.bin_mhz:opts.axis_mhz(2);
counts = zeros(numel(edges) - 1, 3);
for g = 1:3    % one group at a time; built-ins considered: histcounts counts one vector per call
    counts(:, g) = histcounts(f(group == g), edges)';
end

fig = figure(Visible="off", Units="pixels", Position=[100 100 1400 600]);
cleanup = onCleanup(@() close(fig));
theme(fig, "light");                 % R2025 figures follow the desktop theme; a saved figure is always light
centers = edges(1:end-1) + opts.bin_mhz / 2;
b = bar(centers, counts, 1, "stacked", EdgeColor="none");
b(1).FaceColor = [0.80 0.15 0.15];   % red: stayed below the split
b(2).FaceColor = [0.60 0.60 0.60];   % gray: at or above the split, didn't move
b(3).FaceColor = [0.12 0.40 0.75];   % blue: moved
xlim(opts.axis_mhz);
xticks(opts.axis_mhz(1):50:opts.axis_mhz(2));
xline(opts.split_mhz, "k--", HandleVisibility="off");
grid on
box off
xlabel("Frequency (MHz)");
ylabel("Frequency assignments (records) per " + opts.bin_mhz + " MHz");
n = [sum(group == 1), sum(group == 2), sum(group == 3)];
legend(b, ["Stayed below " + opts.split_mhz + " MHz (" + n(1) + ")", ...
    "At or above " + opts.split_mhz + " MHz, didn't move (" + n(2) + ")", ...
    "Moved (" + n(3) + ")"], Location="northeast");
t = opts.title;
if t == ""
    t = "Frequency assignments after the plan";
end
title(["DRAFT//PRE-DECISIONAL"; t + " (" + numel(f) + " records)"]);
exportgraphics(fig, out_png, Resolution=opts.resolution);

s = struct(edges_mhz=edges, counts=counts, n_stayed_low=n(1), n_stayed_high=n(2), n_moved=n(3), n_records=numel(f));
end
