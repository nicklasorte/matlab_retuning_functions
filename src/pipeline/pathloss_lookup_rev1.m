function pl = pathloss_lookup_rev1(app, file, screen, map)
%pathloss_lookup_rev1  ITM path loss and takeoff angles per pair from a path loss stage workbook's file.
%
%   pl = pathloss_lookup_rev1(app, file, screen, map) reads an earlier run's
%   step2_itm_pathloss file (tx_serial, rx_serial, pathloss_db,
%   elev_tx_deg, elev_rx_deg) and returns, for each row of map
%   (screen_row), that pair's values matched by transmitter and receiver
%   serial (screen.tx_serial, screen.rx_serial): screen_row, pathloss_db,
%   elev_tx_deg, elev_rx_deg, in map's order.
%
%   Errors: retune:pathlossLookup (a pair listed twice, a pair the file
%   lacks).
%
%   Built-ins: detectImportOptions, setvartype, readtable, ismember.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    file (1, 1) string
    screen table
    map table
end
o = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve");
o = setvartype(o, ["tx_serial", "rx_serial"], "string");
o = setvartype(o, ["pathloss_db", "elev_tx_deg", "elev_rx_deg"], "double");
L = readtable(file, o);
key = L.tx_serial + "|" + L.rx_serial;
if numel(unique(key)) ~= numel(key)
    error("retune:pathlossLookup", "%s lists a pair more than once.", file);
end
want = screen.tx_serial(map.screen_row) + "|" + screen.rx_serial(map.screen_row);
[ok, k] = ismember(want, key);
if ~all(ok)
    error("retune:pathlossLookup", "%s lacks %d of the %d ITM paths this run needs.", file, sum(~ok), numel(ok));
end
pl = table(map.screen_row, L.pathloss_db(k), L.elev_tx_deg(k), L.elev_rx_deg(k), ...
    VariableNames=["screen_row", "pathloss_db", "elev_tx_deg", "elev_rx_deg"]);
end
