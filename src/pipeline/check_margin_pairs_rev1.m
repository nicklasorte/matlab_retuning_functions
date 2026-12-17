function M = check_margin_pairs_rev1(app, plan, M)
%check_margin_pairs_rev1  Which margin pairs a plan meets, at the end and during the switch.
%
%   M = check_margin_pairs_rev1(app, plan, M) checks each margin pair of M
%   (a, b, soft_mhz; cpsat_margin_rows_rev1) against the plan with its own
%   code (not the solver's):
%     - end: the two records end at least soft_mhz apart (the new
%       frequency of a moved record, the current frequency otherwise);
%     - switch: while one record has switched and the other hasn't, they
%       are at least soft_mhz apart. A record that switches first must
%       clear the other's current frequency; two records with the same
%       switch position must each clear the other's current frequency; a
%       moved record clears the current frequency of a record that stays.
%   A pair with a released record is met (a released record binds
%   nothing).
%
%   plan  table: radar_id, current_freq_mhz, new_freq_mhz, moved (0/1),
%         released (0/1), switch_seq (switch position; equal for records
%         that switch together)
%   M     the input with end_gap_mhz, met_end, met_switch, met (both)
%
%   Errors: retune:cpsatMargin (a pair names a record not in the plan).
%
%   Built-ins: ismember, abs (a loop-free test on the pair vectors).
arguments
    app %#ok<INUSA> headless-first signature
    plan table
    M table
end
ids = string(plan.radar_id);
[ok_a, ia] = ismember(string(M.a), ids);
[ok_b, ib] = ismember(string(M.b), ids);
if ~all(ok_a & ok_b)
    error("retune:cpsatMargin", "%d margin pairs name a record that isn't in the plan.", nnz(~(ok_a & ok_b)));
end
tol = 1e-9;
s = M.soft_mhz;
cur = plan.current_freq_mhz; new = plan.new_freq_mhz;
mv = plan.moved == 1 & plan.released == 0;
rel = plan.released == 1;
seq = plan.switch_seq;
endf = cur; endf(mv) = new(mv);
gap = abs(endf(ia) - endf(ib));
met_end = gap >= s - tol;
ma = mv(ia); mb = mv(ib);
clr = @(x, y, k) abs(new(x(k)) - cur(y(k))) >= s(k) - tol;     % x's new frequency clears y's current, pairs k
sw = true(height(M), 1);
both = ma & mb;
first_a = seq(ia) < seq(ib); first_b = seq(ib) < seq(ia);
same = ~first_a & ~first_b;
k = both & first_a;
sw(k) = clr(ia, ib, k);
k = both & first_b;
sw(k) = clr(ib, ia, k);
k = both & same;
sw(k) = clr(ia, ib, k) & clr(ib, ia, k);
k = ma & ~mb;
sw(k) = clr(ia, ib, k);
k = mb & ~ma;
sw(k) = clr(ib, ia, k);
r = rel(ia) | rel(ib);
met_end(r) = true; sw(r) = true;
M.end_gap_mhz = gap;
M.met_end = met_end;
M.met_switch = sw;
M.met = met_end & sw;
end
