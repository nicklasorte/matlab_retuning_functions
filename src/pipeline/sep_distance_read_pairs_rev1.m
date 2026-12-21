function E = sep_distance_read_pairs_rev1(eval_csv, column)
%SEP_DISTANCE_READ_PAIRS_REV1 Read the columns separation_by_distance_rev1 needs from an evaluated pairs file.
%   E = SEP_DISTANCE_READ_PAIRS_REV1(eval_csv) reads pair_id, category,
%   basis, tx_serial, rx_serial and delta_f_calculated_mhz (or the column
%   named by the second argument) from the link budget's evaluated pairs
%   file, .csv or .csv.gz (gunzip into a temporary folder; readtable does
%   not read gzip). Serials and text columns read as strings, so a serial
%   made only of digits keeps its leading zeros.
%   Errors: retune:missingColumn.
%   Built-ins: detectImportOptions, setvartype, readtable, gunzip.
arguments
    eval_csv (1, 1) string {mustBeFile}
    column (1, 1) string = "delta_f_calculated_mhz"
end
f = eval_csv;
if endsWith(f, ".gz")
    tmp = tempname;
    mkdir(tmp);
    c = onCleanup(@() rmdir(tmp, "s"));
    f = string(gunzip(f, tmp));
end
o = detectImportOptions(f, Delimiter=",");
need = ["pair_id", "category", "basis", "tx_serial", "rx_serial", column];
miss = setdiff(need, string(o.VariableNames), "stable");
if ~isempty(miss)
    error("retune:missingColumn", "%s lacks columns: %s", eval_csv, strjoin(miss, ", "));
end
o.SelectedVariableNames = cellstr(need);
o = setvartype(o, cellstr(["category", "basis", "tx_serial", "rx_serial"]), "string");
o = setvartype(o, cellstr(column), "double");
E = readtable(f, o);
E.Properties.UserData = struct(source=eval_csv, column=column);
end
