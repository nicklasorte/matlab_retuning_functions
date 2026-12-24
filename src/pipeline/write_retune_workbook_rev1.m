function write_retune_workbook_rev1(app, file, gmf, T, sheets, run_dirs, opts)
%write_retune_workbook_rev1  Write the link budget pairs and each plan's frequencies to one Excel workbook.
%
%   write_retune_workbook_rev1(app, file, gmf, T, sheets, run_dirs,
%   groups=...) writes:
%     "Link budget"  one row per directed pair of T
%                    (link_budget_pair_rows_rev1): both radars' record,
%                    location and frequency, every link budget term, and
%                    the separations
%     sheets(k)      one row per step 1 record, with its frequency today
%                    and in the plan of run_dirs(k)
%                    (plan_frequency_rows_rev1)
%   gmf     step 1 table; also needs family, agency, city, state, lat_deg,
%           lon_deg, ant_height_m
%   groups  n x 2 string: "family/agency" ("*" for any agency) and the
%           group name shown; the first match wins
%   Option page_header: text at the top of every printed page.
%   An existing file is replaced only when the new one is complete.
%
%   Errors: retune:workbook (a record with no group, a sheet name that
%   Excel doesn't take or that repeats).
%
%   Built-ins: writetable, then format_workbook_rev1 for the formats.
arguments
    app
    file (1, 1) string
    gmf table
    T table
    sheets (1, :) string
    run_dirs (1, :) string
    opts.groups (:, 2) string
    opts.page_header (1, 1) string = ""
end
names = ["Link budget", sheets];
if numel(sheets) ~= numel(run_dirs) || any(strlength(names) == 0 | strlength(names) > 31) || numel(unique(lower(names))) ~= numel(names) ...
        || any(contains(names, ["\", "/", "?", "*", "[", "]", ":"]))
    error("retune:workbook", "Give one plan folder per sheet, and sheet names of 1 to 31 characters, all different, without \\ / ? * [ ] :.");
end
grp = group_names(gmf, opts.groups);
id = string(gmf.gmf_serial);
[~, a] = ismember(T.tx_serial, id);
[~, b] = ismember(T.rx_serial, id);
yn = ["No"; "Yes"];
% Each row: column header, values, width, decimals shown (NaN: text).
C = [side("Interferer", a, T.tx_type); side("Victim", b, T.rx_type)
    {"Distance (km)", T.distance_km, 10, 1
    "Transmit peak power (dBm)", T.tx_peak_power_dbm, 11, 1
    "Transmit loss (dB)", T.tx_loss_db, 10, 1
    "Mutual antenna gain (dBi)", T.mag_dbi, 11, 1
    "Mutual antenna gain basis", T.gain_basis, 24, NaN
    "Path loss (dB)", T.pathloss_db, 10, 1
    "Receive loss (dB)", T.rx_loss_db, 10, 1
    "On-tune rejection (dB)", T.otr_db, 10, 1
    "Interference on one channel (dBm)", T.interference_dbm, 13, 1
    "Receiver bandwidth (MHz)", T.rx_bandwidth_mhz, 11, 2
    "Receiver noise figure (dB)", T.rx_noise_figure_db, 11, 1
    "Receiver noise (dBm)", T.rx_noise_dbm, 10, 1
    "I/N on one channel (dB)", T.i_n_on_tune_db, 11, 1
    "Separation today (MHz)", T.current_mhz, 11, 1
    "Frequency-dependent rejection today (dB)", T.fdr_current_db, 14, 1
    "I/N today (dB)", T.i_n_current_db, 10, 1
    "Calculated separation (MHz); blank: none works", T.calculated_mhz, 14, 0
    "Calculated separation with the ceiling (MHz)", T.ceiling_mhz, 14, 0
    "Hybrid separation (MHz)", T.hybrid_mhz, 11, 1
    "Hybrid set by", T.set_by, 19, NaN
    "Hybrid, larger of both directions (MHz)", T.pair_hybrid_mhz, 14, 1
    "Margin pair", yn(1 + T.margin), 9, NaN
    "Separation with the margin (MHz)", T.with_margin_mhz, 13, 1}];
F = cell(1, numel(sheets));
for k = 1:numel(sheets)    % one plan per sheet; read them all before writing
    F{k} = plan_frequency_rows_rev1(app, gmf, run_dirs(k));
end
tmp = string(tempname) + ".xlsx";
c = onCleanup(@() delete_if_there(tmp));
w = cell(1, numel(names));
d = cell(1, numel(names));
[w{1}, d{1}] = write_sheet(C, tmp, names(1));
for k = 1:numel(sheets)
    C = [side("", (1:height(gmf))', string(gmf.radar_type))
        {"New frequency (MHz)", F{k}.new_freq_mhz, 12, 1
        "Change (MHz)", F{k}.change_mhz, 10, 1
        "Status", F{k}.status, 11, NaN
        "Switch wave", F{k}.switch_wave, 9, 0}];
    [w{k + 1}, d{k + 1}] = write_sheet(C, tmp, names(k + 1));
end
format_workbook_rev1(app, tmp, w, d, page_header=opts.page_header);
[ok, msg] = movefile(tmp, file, "f");
if ~ok
    error("retune:workbook", "Can't write %s (open in Excel?): %s", file, msg);
end

    function c = side(who, r, type)
        % Record, location and frequency today of the records r.
        h = ["Group", "Radar type", "GMF serial", "City", "State", "Latitude (deg)", "Longitude (deg)", "Antenna height (m)", "Frequency today (MHz)"];
        if who ~= ""
            h = who + " " + ["group", "type", "GMF serial", "city", "state", "latitude (deg)", "longitude (deg)", "antenna height (m)", "frequency today (MHz)"];
        end
        v = {grp(r); type; id(r); string(gmf.city(r)); string(gmf.state(r)); gmf.lat_deg(r); gmf.lon_deg(r); gmf.ant_height_m(r); gmf.gmf_freq_mhz(r)};
        c = [cellstr(h'), v, {13; 11; 14; 21; 9; 11; 11; 11; 12}, {NaN; NaN; NaN; NaN; NaN; 4; 4; 1; 1}];
    end
end

function [w, d] = write_sheet(C, file, sheet)
writetable(table(C{:, 2}, VariableNames=string(C(:, 1))), file, Sheet=sheet, AutoFitWidth=false);
w = [C{:, 3}];
d = [C{:, 4}];
end

function delete_if_there(f)
if isfile(f), delete(f); end
end

function g = group_names(gmf, rules)
g = strings(height(gmf), 1);
f = string(gmf.family);
a = string(gmf.agency);
for k = size(rules, 1):-1:1     % last to first, so the first match wins
    r = split(rules(k, 1), "/");
    if numel(r) ~= 2
        error("retune:workbook", "A group rule must be family/agency (got %s).", rules(k, 1));
    end
    g(f == r(1) & (a == r(2) | r(2) == "*")) = rules(k, 2);
end
if any(g == "")
    k = find(g == "", 1);
    error("retune:workbook", "%d records match no group rule (first: %s/%s).", nnz(g == ""), f(k), a(k));
end
end
