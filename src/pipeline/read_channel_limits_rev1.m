function L = read_channel_limits_rev1(app, csv_file)
%READ_CHANNEL_LIMITS_REV1 Per-record forbidden channels for step 3.
%   L = READ_CHANNEL_LIMITS_REV1(app, csv_file) reads a CSV with columns
%   record_id, forbid_lo_mhz, forbid_hi_mhz (one row per forbidden range,
%   inclusive, MHz; several rows per record allowed; other columns, such as
%   a source, are kept) and checks it.
%
%   Errors: retune:limits (missing columns, a bound that isn't a finite
%   number, lo above hi, a repeated row).
%   Built-ins: detectImportOptions, setvartype, unique.
arguments
    app %#ok<INUSA> headless-first signature
    csv_file (1, 1) string {mustBeFile}
end
io = detectImportOptions(csv_file, Delimiter=",", TextType="string");
need = ["record_id", "forbid_lo_mhz", "forbid_hi_mhz"];
if ~all(ismember(need, string(io.VariableNames)))
    error("retune:limits", "%s needs columns %s.", csv_file, strjoin(need, ", "));
end
io = setvartype(io, "record_id", "string");
io = setvartype(io, ["forbid_lo_mhz", "forbid_hi_mhz"], "double");
L = readtable(csv_file, io);
L.record_id = strtrim(L.record_id);
bad = ~isfinite(L.forbid_lo_mhz) | ~isfinite(L.forbid_hi_mhz) | L.forbid_lo_mhz > L.forbid_hi_mhz | L.record_id == "";
if any(bad)
    error("retune:limits", "%s: rows need a record_id and finite forbid_lo_mhz <= forbid_hi_mhz (%d bad rows).", csv_file, nnz(bad));
end
[~, ia] = unique(compose("%s|%.6f|%.6f", L.record_id, L.forbid_lo_mhz, L.forbid_hi_mhz));
if numel(ia) ~= height(L)
    error("retune:limits", "%s has repeated rows.", csv_file);
end
end
