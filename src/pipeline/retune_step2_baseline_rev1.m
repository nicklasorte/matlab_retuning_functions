function out = retune_step2_baseline_rev1(app, env, opts)
%retune_step2_baseline_rev1  Step 2f: the link budget at today's frequencies (baseline).
%
%   out = retune_step2_baseline_rev1(app, env, eval_csv=..., radar_csv=...,
%   out_folder=..., run_id=..., bands=..., criteria=..., i_n_kind=...)
%   reads the link budget's evaluated list (every directed record pair,
%   with today's GMF separation, FDR, and single-entry I/N from
%   required_separation_rev1) and writes, to out_folder:
%
%     baseline_pairs_<run_id>.csv     one row per pair with an I/N today
%                                     (inside the screen) or a rule
%                                     (colocated, cosited): band of the
%                                     victim, today's and calculated
%                                     separation, shortfall, I/N, and for
%                                     each criterion its value, the excess
%                                     (I/N minus criterion), and exceeds
%     baseline_victims_<run_id>.csv   one row per receiver record: band,
%                                     interferers with an I/N, worst
%                                     single-entry I/N and its interferer,
%                                     interferers over each criterion,
%                                     aggregate I/N, rule exceedances
%     baseline_summary_<run_id>.csv   by band and type pair: pairs, and per
%                                     criterion the pairs that exceed and
%                                     the median, 90th percentile, and
%                                     largest excess among them
%     baseline_bands_<run_id>.csv     by band: victims, and per criterion
%                                     victims whose worst single entry or
%                                     aggregate is over it
%
%   bands     "lo-hi;lo-hi" in MHz; a victim is in a band when lo <= f < hi
%             (the last band includes hi). A victim outside every band
%             gets band "other".
%   criteria  ";" list: "pair" (each pair's in_db from pair_inputs) or a
%             number in dB (one criterion for every pair). Column suffix:
%             "pair", or the number with minus as m (-6 -> m6).
%   i_n_kind  text written on every pair row (peak or average,
%             single-entry).
%
%   The aggregate I/N is the power sum of the single-entry I/N of every
%   interferer with an I/N, each at its own pair's coupling percentile: an
%   upper bound, labeled so (aggregate_kind). A victim's aggregate is
%   compared with the smallest criterion among its pairs. Pairs outside
%   the screen have no I/N and don't count.
%
%   Errors: retune:baseline.
%
%   env: allowed_root (outputs must be under it; "" skips the check).
%
%   Built-ins: readtable, writetable, accumarray, prctile, findgroups,
%   splitapply.

arguments (Input)
    app
    env (1, 1) struct
    opts.eval_csv (1, 1) string
    opts.radar_csv (1, 1) string
    opts.out_folder (1, 1) string
    opts.run_id (1, 1) string
    opts.bands (1, 1) string
    opts.criteria (1, 1) string
    opts.i_n_kind (1, 1) string
end
arguments (Output)
    out {mustBeText, mustBeNonempty, mustBeFile}    % the files this step wrote
end

if isfield(env, "allowed_root") && env.allowed_root ~= "" && ...
        ~startsWith(string(java.io.File(char(opts.out_folder)).getCanonicalPath()), ...
        string(java.io.File(char(env.allowed_root)).getCanonicalPath()))
    error("retune:baseline", "Output folder %s is outside %s.", opts.out_folder, env.allowed_root);
end
[lo, hi, band_names] = parse_bands(opts.bands);
[crit_val, crit_name] = parse_criteria(opts.criteria);

E = read_text_ids(opts.eval_csv, ["category", "basis", "tx_serial", "rx_serial", "tx_type", "rx_type"]);
need = ["pair_id", "category", "tx_serial", "rx_serial", "tx_type", "rx_type", "tx_gmf_freq_mhz", ...
    "rx_gmf_freq_mhz", "delta_f_current_mhz", "delta_f_calculated_mhz", "in_db", "i_n_current_db", "current_exceeds"];
miss = setdiff(need, string(E.Properties.VariableNames));
if ~isempty(miss)
    error("retune:baseline", "The evaluated list has no %s (link budget code before the today's-state columns?).", ...
        strjoin(miss, ", "));
end
E.current_exceeds = to_logical(E.current_exceeds);
R = read_text_ids(opts.radar_csv, ["gmf_serial", "radar_type"]);

% Pairs with an I/N today, or a rule.
rule = ismember(E.category, ["colocated", "cosited"]);
P = E(isfinite(E.i_n_current_db) | rule, :);
P = P(:, intersect(["pair_id", "category", "basis", "tx_serial", "rx_serial", "tx_type", "rx_type", ...
    "tx_gmf_freq_mhz", "rx_gmf_freq_mhz", "delta_f_current_mhz", "delta_f_calculated_mhz", "fdr_current_db", ...
    "i_n_current_db", "in_db", "current_exceeds"], string(E.Properties.VariableNames), "stable"));
if ismember("gmf_radar_type", string(R.Properties.VariableNames))    % replacement scenario: the GMF type too
    R.gmf_radar_type = string(R.gmf_radar_type);
    [~, it] = ismember(P.tx_serial, R.gmf_serial);
    [~, ir] = ismember(P.rx_serial, R.gmf_serial);
    if any(it == 0 | ir == 0)
        error("retune:baseline", "A pair names a record that isn't in the radar table.");
    end
    P.tx_gmf_radar_type = R.gmf_radar_type(it);
    P.rx_gmf_radar_type = R.gmf_radar_type(ir);
end
P.band = band_of(P.rx_gmf_freq_mhz, lo, hi, band_names);
P.shortfall_mhz = max(0, P.delta_f_calculated_mhz - P.delta_f_current_mhz);    % NaN when unsolvable
P.i_n_kind = repmat(opts.i_n_kind, height(P), 1);
lbp = isfinite(P.i_n_current_db);
for k = 1:numel(crit_val)
    c = crit_val(k) * ones(height(P), 1);
    if isnan(crit_val(k))
        c = P.in_db;
    end
    P.("criterion_" + crit_name(k) + "_db") = c;
    P.("excess_" + crit_name(k) + "_db") = P.i_n_current_db - c;
    ex = P.i_n_current_db > c;
    ex(~lbp) = P.current_exceeds(~lbp);    % colocated and cosited: today's offset against the rule
    P.("exceeds_" + crit_name(k)) = ex;
end

% Victims: every receiver record in the evaluated list.
[vs, iv] = unique(E.rx_serial, "stable");
nv = numel(vs);
V = table(vs, E.rx_type(iv), E.rx_gmf_freq_mhz(iv), VariableNames=["rx_serial", "rx_type", "rx_gmf_freq_mhz"]);
if ismember("rx_gmf_radar_type", string(P.Properties.VariableNames))
    [~, ir] = ismember(vs, R.gmf_serial);
    V.rx_gmf_radar_type = R.gmf_radar_type(ir);
end
V.band = band_of(V.rx_gmf_freq_mhz, lo, hi, band_names);
L = P(lbp, :);
[~, vk] = ismember(L.rx_serial, vs);
V.n_interferers = accumarray(vk, 1, [nv 1]);
V.worst_i_n_db = NaN(nv, 1);
V.worst_tx_serial = strings(nv, 1);
V.aggregate_i_n_db = NaN(nv, 1);
min_crit = NaN(nv, 1);
for v = find(V.n_interferers > 0)'    % per victim; built-ins considered: splitapply returns no argmax with its serial
    m = find(vk == v);
    [V.worst_i_n_db(v), j] = max(L.i_n_current_db(m));
    V.worst_tx_serial(v) = L.tx_serial(m(j));
    V.aggregate_i_n_db(v) = 10*log10(sum(10.^(L.i_n_current_db(m)/10)));
    min_crit(v) = min(L.in_db(m));
end
V.aggregate_kind = repmat("aggregate upper bound: power sum of single-entry I/N, each pair at its own coupling percentile", nv, 1);
for k = 1:numel(crit_val)
    V.("n_over_" + crit_name(k)) = accumarray(vk, double(L.("exceeds_" + crit_name(k))), [nv 1]);
end
[~, rk] = ismember(P.rx_serial(~lbp), vs);
V.n_rule_exceed = accumarray(rk, double(P.current_exceeds(~lbp)), [nv 1]);

% Summary by band and type pair (pairs with an I/N).
[g, keys] = findgroups(L(:, ["band", "tx_type", "rx_type"]));
S = keys;
S.n_pairs = splitapply(@numel, L.i_n_current_db, g);
for k = 1:numel(crit_val)
    nm = crit_name(k);
    ex = L.("exceeds_" + nm);
    xs = L.("excess_" + nm + "_db");
    S.("n_exceed_" + nm) = splitapply(@sum, double(ex), g);
    S.("median_excess_exceeding_" + nm + "_db") = splitapply(@(x, e) stat(x(e), @median), xs, ex, g);
    S.("p90_excess_exceeding_" + nm + "_db") = splitapply(@(x, e) stat(x(e), @(y) prctile(y, 90)), xs, ex, g);
    S.("max_excess_" + nm + "_db") = splitapply(@(x, e) stat(x(e), @max), xs, ex, g);
end

% By band: victims over each criterion (worst single entry, aggregate).
ub = unique(V.band, "stable");
B = table(ub, VariableNames="band");
for b = 1:numel(ub)
    in_b = V.band == ub(b);
    B.n_victims(b) = nnz(in_b);
    B.n_victims_with_interferers(b) = nnz(in_b & V.n_interferers > 0);
    for k = 1:numel(crit_val)
        c = crit_val(k) * ones(nv, 1);
        if isnan(crit_val(k))
            c = min_crit;
        end
        B.("n_victims_over_" + crit_name(k))(b) = nnz(in_b & V.("n_over_" + crit_name(k)) > 0);
        B.("n_victims_aggregate_over_" + crit_name(k))(b) = nnz(in_b & V.aggregate_i_n_db > c);
    end
    B.n_victims_rule_exceed(b) = nnz(in_b & V.n_rule_exceed > 0);
end

names = "baseline_" + ["pairs", "victims", "summary", "bands"] + "_" + opts.run_id + ".csv";
out = fullfile(opts.out_folder, names)';
tabs = {P, V, S, B};
for k = 1:4
    writetable(tabs{k}, out(k));
end
retune_say_rev1(app, sprintf("Step 2f baseline: %d pairs with an I/N today, %d victims; over %s: %s pairs", ...
    nnz(lbp), nv, strjoin(crit_name, " / "), strjoin(string(arrayfun(@(k) nnz(L.("exceeds_" + crit_name(k))), 1:numel(crit_val))), " / ")));
end

% -------------------------------------------------------------------------
function [lo, hi, names] = parse_bands(text)
items = strtrim(split(text, ";"));
items = items(items ~= "");
lo = NaN(numel(items), 1);
hi = NaN(numel(items), 1);
for k = 1:numel(items)    % a few bands; built-ins considered: split and str2double parse each
    v = str2double(split(items(k), "-"));
    if numel(v) ~= 2 || any(isnan(v)) || v(2) <= v(1)
        error("retune:baseline", "Bands need lo-hi items in MHz; got %s.", items(k));
    end
    lo(k) = v(1);
    hi(k) = v(2);
end
if isempty(items)
    error("retune:baseline", "No bands given.");
end
names = items;
end

function [val, name] = parse_criteria(text)
items = strtrim(split(text, ";"));
items = items(items ~= "");
if isempty(items)
    error("retune:baseline", "No criteria given.");
end
val = NaN(numel(items), 1);
name = strings(numel(items), 1);
for k = 1:numel(items)
    if lower(items(k)) == "pair"
        name(k) = "pair";
    else
        val(k) = str2double(items(k));
        if isnan(val(k))
            error("retune:baseline", "A criterion is ""pair"" or a number in dB; got %s.", items(k));
        end
        name(k) = replace(string(val(k)), ["-", "."], ["m", "p"]);
    end
end
if numel(unique(name)) < numel(name)
    error("retune:baseline", "A criterion is listed twice.");
end
end

function b = band_of(f, lo, hi, names)
b = repmat("other", numel(f), 1);
for k = numel(lo):-1:1
    in = f >= lo(k) & (f < hi(k) | (k == numel(lo) & f == hi(k)));
    b(in) = names(k);
end
end

function T = read_text_ids(file, text_cols)
% Identity columns as text (serials stay as written).
o = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
cols = intersect(text_cols, string(o.VariableNames));
o = setvartype(o, cols, "string");
T = readtable(file, o);
end

function tf = to_logical(v)
if islogical(v)
    tf = v;
elseif isnumeric(v)
    tf = v ~= 0 & ~isnan(v);
else
    tf = ismember(lower(strtrim(string(v))), ["true", "1"]);
end
end

function s = stat(x, f)
if isempty(x)
    s = NaN;
else
    s = f(x);
end
end
