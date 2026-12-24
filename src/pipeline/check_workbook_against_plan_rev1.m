function n = check_workbook_against_plan_rev1(app, T, gmf, run_dir)
%check_workbook_against_plan_rev1  The workbook's separations and margin pairs against the ones a plan was solved with.
%
%   n = check_workbook_against_plan_rev1(app, T, gmf, run_dir) compares T
%   (link_budget_pair_rows_rev1) with the step 3 run folder, for the
%   records of its plan that are different radars:
%     edges_<run>.csv   every separation above 0 MHz: the same pairs and
%                       the same hybrid_mhz
%     margin_<run>.csv  (when the run has a margin) the same margin pairs
%                       and the same separation
%   n  struct: separations and margin_pairs, the numbers compared
%      (margin_pairs is NaN with no margin file), and same_place: plan
%      separations between two radars at the same coordinates, which have
%      no path loss or I/N and so no workbook row (not compared)
%
%   Errors: retune:workbook on any difference.
%
%   Built-ins: readtable, ismember, setxor.
arguments
    app %#ok<INUSA> headless-first signature
    T table
    gmf table
    run_dir (1, 1) string
end
[~, run] = fileparts(run_dir);
P = read_cols(fullfile(run_dir, "plan_" + run + ".csv"), "radar_id", strings(1, 0));
E = read_cols(fullfile(run_dir, "edges_" + run + ".csv"), ["tx", "rx"], "required_mhz");
id = string(gmf.gmf_serial);
radar = findgroups(gmf.site_id, string(gmf.radar_type), string(gmf.location_key));
in = @(s) ismember(s, P.radar_id);
[~, a] = ismember(E.tx, id);
[~, b] = ismember(E.rx, id);
if any(a == 0 | b == 0)
    error("retune:workbook", "%s names a record that isn't in the step 1 table.", run);
end
E = E(in(E.tx) & in(E.rx) & E.required_mhz > 0 & radar(a) ~= radar(b), :);
[~, a] = ismember(E.tx, id);
[~, b] = ismember(E.rx, id);
here = gmf.lat_deg(a) == gmf.lat_deg(b) & gmf.lon_deg(a) == gmf.lon_deg(b);
E = E(~here, :);
H = T(in(T.tx_serial) & in(T.rx_serial) & T.hybrid_mhz > 0, :);
ke = E.tx + "|" + E.rx;
kh = H.tx_serial + "|" + H.rx_serial;
d = setxor(ke, kh);
if ~isempty(d)
    error("retune:workbook", "%d pairs have a separation in the workbook or in plan %s, but not both (first: %s).", numel(d), run, d(1));
end
[~, k] = ismember(kh, ke);
bad = abs(H.hybrid_mhz - E.required_mhz(k)) > 1e-6;
if any(bad)
    error("retune:workbook", "%d separations differ from plan %s (first: %s).", nnz(bad), run, kh(find(bad, 1)));
end
n = struct(separations=numel(kh), margin_pairs=NaN, same_place=nnz(here));
mf = fullfile(run_dir, "margin_" + run + ".csv");
if ~isfile(mf)
    return
end
M = read_cols(mf, ["a", "b"], "soft_mhz");
G = T(T.margin & in(T.tx_serial) & in(T.rx_serial), :);
km = pair_key(M.a, M.b);
kg = pair_key(G.tx_serial, G.rx_serial);
d = setxor(km, kg);
if ~isempty(d)
    error("retune:workbook", "%d margin pairs are in the workbook or in plan %s, but not both (first: %s). The screening I/N must be the margin's.", numel(d), run, d(1));
end
[~, k] = ismember(kg, km);
if any(abs(G.with_margin_mhz - M.soft_mhz(k)) > 1e-6)
    error("retune:workbook", "The margin separation differs from plan %s.", run);
end
n.margin_pairs = numel(unique(km));
end

function k = pair_key(x, y)
sw = x > y;
a = x; a(sw) = y(sw);
b = y; b(sw) = x(sw);
k = a + "|" + b;
end

function T = read_cols(f, text_cols, num_cols)
if ~isfile(f)
    error("retune:workbook", "File not found: %s", f);
end
o = detectImportOptions(f, Delimiter=",");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
miss = setdiff([text_cols, num_cols], string(o.VariableNames), "stable");
if ~isempty(miss)
    error("retune:workbook", "%s needs columns %s.", f, strjoin(miss, ", "));
end
o.SelectedVariableNames = cellstr([text_cols, num_cols]);
o = setvartype(o, cellstr(text_cols), "string");
if ~isempty(num_cols), o = setvartype(o, cellstr(num_cols), "double"); end
T = readtable(f, o);
end
