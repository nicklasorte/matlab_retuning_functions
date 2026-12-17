function [M, F] = cpsat_margin_rows_rev1(app, P, E, eval_file, soft_mhz, w_soft, nexrad_family)
%cpsat_margin_rows_rev1  Best-effort margin pairs for the CP-SAT step 3.
%
%   [M, F] = cpsat_margin_rows_rev1(app, P, E, eval_file, soft_mhz, w_soft,
%   nexrad_family) finds the record pairs that the hard rows let share a
%   channel but that a stricter link budget flags: a pair (either
%   direction) is a margin pair when
%     - neither direction has a hard row above 0 MHz in E (the rows after
%       every cap, cpsat_problem_rev1), and
%     - in the stricter link budget's evaluated list eval_file (columns
%       tx_serial, rx_serial, delta_f_calculated_mhz), one direction has a
%       calculated separation above 0 MHz or NaN (no separation in the
%       search works). The calculated value, not the required one, since
%       the required value is capped at today's separation.
%   Pairs inside one radar (same radar_group), pairs with a record not in
%   P (released or out of the problem), and pairs of two records that
%   can't move (step 0) are left out; the last go to F.
%
%   P  table: radar_id, family, radar_group, step, current_freq_mhz
%   E  table: tx, rx, required_mhz
%   M  table, one row per unordered pair: a, b, soft_mhz, w_soft, stage
%      ("B" when either record is of nexrad_family, else "A"),
%      calc_mhz (the larger calculated separation of the two directions;
%      NaN when either is unsolvable)
%   F  table: a, b, gap_mhz (today's gap of the pairs that can't change)
%
%   Errors: retune:cpsatMargin (bad inputs).
%
%   Built-ins: readtable, ismember, unique, accumarray (the larger value
%   per pair; groupsummary considered, but NaN must win).
arguments
    app %#ok<INUSA> headless-first signature
    P table
    E table
    eval_file (1, 1) string
    soft_mhz (1, 1) double {mustBePositive, mustBeFinite}
    w_soft (1, 1) double {mustBeFinite}
    nexrad_family (1, 1) string
end
if ~isfile(eval_file)
    error("retune:cpsatMargin", "No margin link budget list: %s", eval_file);
end
B = readtable(eval_file, TextType="string", Delimiter=",");
need = ["tx_serial", "rx_serial", "delta_f_calculated_mhz"];
if ~all(ismember(need, string(B.Properties.VariableNames)))
    error("retune:cpsatMargin", "%s needs columns %s.", eval_file, strjoin(need, ", "));
end
ids = string(P.radar_id);
ta = string(B.tx_serial); ra = string(B.rx_serial);
calc = double(B.delta_f_calculated_mhz);
[in_a, ia] = ismember(ta, ids);
[in_b, ib] = ismember(ra, ids);
flag = (calc > 0 | isnan(calc)) & in_a & in_b;
flag(flag) = P.radar_group(ia(flag)) ~= P.radar_group(ib(flag));
hard = E.required_mhz > 0;
busy = unique(pair_key(string(E.tx(hard)), string(E.rx(hard))));
k = pair_key(ta(flag), ra(flag));
c = calc(flag);
keep = ~ismember(k, busy);
k = k(keep); c = c(keep);
[u, ~, j] = unique(k);
cm = accumarray(j, c, [numel(u), 1], @(v) max_nan(v));
ab = split(u, "|");
if isempty(u)
    ab = strings(0, 2);
end
ab = reshape(ab, [], 2);
[~, pa] = ismember(ab(:, 1), ids);
[~, pb] = ismember(ab(:, 2), ids);
fixed = P.step(pa) == 0 & P.step(pb) == 0;
F = table(ab(fixed, 1), ab(fixed, 2), abs(P.current_freq_mhz(pa(fixed)) - P.current_freq_mhz(pb(fixed))), ...
    VariableNames=["a", "b", "gap_mhz"]);
ab = ab(~fixed, :); pa = pa(~fixed); pb = pb(~fixed); cm = cm(~fixed);
nex = string(P.family) == nexrad_family;
stage = repmat("A", numel(pa), 1);
stage(nex(pa) | nex(pb)) = "B";
M = table(ab(:, 1), ab(:, 2), soft_mhz * ones(numel(pa), 1), w_soft * ones(numel(pa), 1), stage, cm, ...
    VariableNames=["a", "b", "soft_mhz", "w_soft", "stage", "calc_mhz"]);
end

function m = max_nan(v)
% The larger calculated separation; NaN (unsolvable) wins.
if any(isnan(v))
    m = NaN;
else
    m = max(v);
end
end

function k = pair_key(x, y)
% "a|b" with a before b (min doesn't take strings; > compares them).
sw = x > y;
a = x; a(sw) = y(sw);
b = y; b(sw) = x(sw);
k = a + "|" + b;
end
