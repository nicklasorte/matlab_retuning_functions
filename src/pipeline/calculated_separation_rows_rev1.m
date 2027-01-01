function L = calculated_separation_rows_rev1(app, eval_file, ceiling_mhz)
%calculated_separation_rows_rev1  Link budget rows from the calculated separation only.
%
%   L = calculated_separation_rows_rev1(app, eval_file, ceiling_mhz) reads
%   the link budget's evaluated pairs file (link_budget_<run>_evaluated.csv,
%   or .csv.gz) and returns one row per directed pair whose calculated
%   separation (delta_f_calculated_mhz) is above 0 MHz or has no working
%   value, with
%     delta_f_required_mhz = min(calculated, ceiling_mhz); a pair with no
%                            working separation gets ceiling_mhz
%     capped_at_ceiling    true where the ceiling set the value
%     capped_at_gmf        false (today's GMF separation isn't used)
%     delta_f_calculated_mhz, tx_gmf_serial, rx_gmf_serial
%   Nick, December 18, 2026: "This should just be another Column that we
%   read from the spreadsheet, which is just the calculated separation and
%   then it doesn't take the littler of the calculated and actual gmf
%   separation." The link budget file itself has no row where the GMF cap
%   set the separation to 0 MHz, so these rows come from the evaluated
%   file; nothing is recalculated.
%
%   Errors: retune:calculatedSeparation (missing file or column, ceiling
%   not above 0).
%
%   Built-ins: gunzip, detectImportOptions, readtable, min.
arguments (Input)
    app %#ok<INUSA> headless-first signature
    eval_file (1, 1) string
    ceiling_mhz (1, 1) double
end
arguments (Output)
    L {must_be_separation_table_rev1(L, "delta_f_required_mhz")}
end
if ~(ceiling_mhz > 0) || ~isfinite(ceiling_mhz)
    error("retune:calculatedSeparation", "The ceiling must be a number above 0 MHz (got %g).", ceiling_mhz);
end
if ~isfile(eval_file)
    error("retune:calculatedSeparation", "Evaluated pairs file not found: %s", eval_file);
end
f = eval_file;
if endsWith(f, ".gz")
    d = tempname; mkdir(d); c = onCleanup(@() rmdir(d, "s"));
    f = string(gunzip(f, d));
end
o = detectImportOptions(f, Delimiter=",");
need = ["tx_serial", "rx_serial", "delta_f_calculated_mhz"];
miss = setdiff(need, string(o.VariableNames));
if ~isempty(miss)
    error("retune:calculatedSeparation", "%s needs columns %s.", eval_file, strjoin(miss, ", "));
end
o.SelectedVariableNames = cellstr(need);
o = setvartype(o, ["tx_serial", "rx_serial"], "string");
o = setvartype(o, "delta_f_calculated_mhz", "double");
E = readtable(f, o);
calc = E.delta_f_calculated_mhz;
keep = calc > 0 | ~isfinite(calc);
calc = calc(keep);
req = min(calc, ceiling_mhz);
req(~isfinite(calc)) = ceiling_mhz;
L = table(E.tx_serial(keep), E.rx_serial(keep), req, calc, req == ceiling_mhz & ~(calc == ceiling_mhz), false(nnz(keep), 1), ...
    VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz", "delta_f_calculated_mhz", "capped_at_ceiling", "capped_at_gmf"]);
end
