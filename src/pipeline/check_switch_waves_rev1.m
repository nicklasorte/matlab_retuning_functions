function C = check_switch_waves_rev1(app, plan, E, W, opts)
%check_switch_waves_rev1  Check that every wave of a switch schedule can retune in any order.
%
%   C = check_switch_waves_rev1(app, plan, E, W, Name=Value) checks the
%   waves W (radar_id, switch_wave) of a plan against its rows E (tx, rx,
%   required_mhz, or a, b, required_mhz), independently of
%   switch_waves_rev1. For every record pair with a row r > 0 (the larger
%   directed row), both moving (new frequency differs from current, not
%   released) and in different radars (radar_group):
%     - same wave: each new frequency is at least r from the other's
%       current frequency, so either may go first;
%     - different waves: the earlier radar's new frequency is at least r
%       from the later radar's current frequency.
%   Name-value: margin (a, b, soft_mhz, met): met rows are checked the same
%   way.
%
%   C: all_pass, n_fail, n_checked, failing (radar_a, radar_b with
%   radar_a < radar_b, wave_a, wave_b, r_mhz, reason).
%
%   Built-ins: ismember, implicit expansion considered; a pass over the row
%   pairs is clearer for the reasons.
arguments
    app %#ok<INUSA> headless-first signature
    plan table
    E table
    W table
    opts.margin table = table()
end
id = string(plan.radar_id);
cur = double(plan.current_freq_mhz); new = double(plan.new_freq_mhz);
rel = false(height(plan), 1);
if ismember("released", string(plan.Properties.VariableNames)), rel = double(plan.released) == 1; end
mv = new ~= cur & ~rel & isfinite(new);
grp = string(plan.radar_group);
[okw, iw] = ismember(id, string(W.radar_id));
if ~all(okw(mv))
    error("retune:switchWaves", "A moving record has no wave.");
end
wv = NaN(height(plan), 1);
wv(okw) = double(W.switch_wave(iw(okw)));
v = string(E.Properties.VariableNames);
if all(ismember(["tx", "rx"], v)), a = string(E.tx); b = string(E.rx); else, a = string(E.a); b = string(E.b); end
r = double(E.required_mhz);
if height(opts.margin) > 0
    Mt = opts.margin(double(opts.margin.met) == 1, :);
    a = [a(:); string(Mt.a)]; b = [b(:); string(Mt.b)]; r = [r(:); double(Mt.soft_mhz)];
end
req = containers.Map("KeyType", "char", "ValueType", "double");
for k = 1:numel(r)
    if r(k) <= 0 || a(k) == b(k), continue, end
    key = char(strjoin(sort([a(k), b(k)]), "|"));
    if isKey(req, key), req(key) = max(req(key), r(k)); else, req(key) = r(k); end
end
keys_ = string(req.keys);
fa = strings(0, 1); fb = strings(0, 1); wa = zeros(0, 1); wb = zeros(0, 1); fr = zeros(0, 1); why = strings(0, 1);
checked = 0;
tol = 1e-9;
for k = 1:numel(keys_)
    pq = split(keys_(k), "|");
    [~, x] = ismember(pq(1), id); [~, y] = ismember(pq(2), id);
    if x == 0 || y == 0 || ~mv(x) || ~mv(y) || grp(x) == grp(y), continue, end
    rk = req(char(keys_(k)));
    checked = checked + 1;
    bad = "";
    if wv(x) == wv(y)
        if abs(new(y) - cur(x)) < rk - tol || abs(new(x) - cur(y)) < rk - tol
            bad = "same wave, and one new frequency is within r of the other's current frequency";
        end
    else
        if wv(x) < wv(y), e = x; l = y; else, e = y; l = x; end
        if abs(new(e) - cur(l)) < rk - tol
            bad = "the earlier radar's new frequency is within r of the later radar's current frequency";
        end
    end
    if bad ~= ""
        fa(end + 1, 1) = id(x); fb(end + 1, 1) = id(y); wa(end + 1, 1) = wv(x); wb(end + 1, 1) = wv(y); %#ok<AGROW> few failures
        fr(end + 1, 1) = rk; why(end + 1, 1) = bad; %#ok<AGROW>
    end
end
F = table(fa, fb, wa, wb, fr, why, VariableNames=["radar_a", "radar_b", "wave_a", "wave_b", "r_mhz", "reason"]);
C = struct(all_pass=height(F) == 0, n_fail=height(F), n_checked=checked, failing=F);
end
