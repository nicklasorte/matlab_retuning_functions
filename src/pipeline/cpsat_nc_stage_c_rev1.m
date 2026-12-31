function [Rc, soft_c, lv] = cpsat_nc_stage_c_rev1(app, Ra, Rb, soft_b, m)
%cpsat_nc_stage_c_rev1  Records of the last solve of the nexrad_clear_single_move baseline: fewest switch waves.
%
%   [Rc, soft_c, lv] = cpsat_nc_stage_c_rev1(app, Ra, Rb, soft_b, m) builds
%   the problem that ranks the switch waves after every other goal (setting
%   waves_last). Ra and Rb are the stage A and stage B records
%   (cpsat_nc_stage_a_rev1 with its rules-across-agencies level,
%   cpsat_nc_stage_b_rev1) and soft_b the stage B margin rows (a, b,
%   soft_mhz, w_soft, level; may be empty). Every radar may move again: the
%   ATC records in their stage A ranges (step 2), the NEXRAD records as in
%   stage B (step 1). The solve starts from the stage B plan and holds every
%   goal but the last at that plan's value (cpsat_assign_rev1 hold_plan).
%
%   Goal levels, from 3 up without gaps:
%     - stage A's guard band levels;
%     - stage B's levels in their order, the margin rows among them;
%     - stage A's rules-across-agencies level, now on every mover, so the
%       last solve can't add a rule for a NEXRAD. It comes after the margin
%       rows, whatever their rank: a met pair can add a rule, so counting
%       the rules first would give up the pair (red team 2026-12-31 RT-01).
%       Every level but the last is held at one plan's value, so the order
%       among them doesn't change what is held otherwise;
%     - last, fewest switch waves over every mover.
%   Stage A's NEXRAD-clear level and its NEXRAD top level have no place
%   here: they are about the NEXRAD frequencies stage A plans with, not the
%   final ones. When stage A meets the NEXRAD-clear goal in full, every ATC
%   frequency in the band meets it too.
%
%   An ATC record that stage B fixed (step 0) while another record of its
%   radar can still move stays fixed: a radar's movers switch together, so
%   freeing it would tie the two (red team 2026-12-31 RT-02).
%
%   lv.cross, lv.waves: the numbers of those two levels.
%
%   Errors: retune:cpsatNc (the records don't match, or no agency level).
%
%   Built-ins: regexp, unique, ismember.
arguments
    app %#ok<INUSA> headless-first signature
    Ra table
    Rb table
    soft_b table
    m (1, 1) struct
end
if ~isequal(string(Ra.record_id), string(Rb.record_id))
    error("retune:cpsatNc", "The stage A and stage B records don't match.");
end
[ka, na] = level_columns(Ra);
[kb, nb] = level_columns(Rb);
cross = ka(na == "w_cross");
if numel(cross) ~= 1
    error("retune:cpsatNc", "Stage A needs one rules-across-agencies level (found %d).", numel(cross));
end
keep_a = setdiff(ka, [3, ka(na == "w_over"), cross]);
base = string(Ra.Properties.VariableNames);
base = base(isnan(level_of(base)));
Rc = Ra(:, base);
nex = m.nex;
for v = base(ismember(base, string(Rb.Properties.VariableNames)))
    Rc.(v)(nex) = Rb.(v)(nex);
end
Rc.step(m.atc & Rc.step > 0) = 2;
grp = string(Rc.group);
half = m.atc & Rc.step > 0 & Rb.step == 0 & ismember(grp, grp(m.atc & Rb.step > 0));
Rc.step(half) = 0;
if ismember("w_keep", base), Rc.w_keep(Rc.step == 0) = 0; end    % a fixed record can't be optional
mv = Rc.step > 0;
k = 2;
for q = keep_a
    k = k + 1;
    Rc = copy_level(Rc, Ra, q, k, na(ka == q));
end
soft_c = soft_b;
ks = zeros(0, 1);
if height(soft_b) > 0, ks = soft_b.level; end
for q = unique([kb(:); ks(:)])'
    k = k + 1;
    Rc = copy_level(Rc, Rb, q, k, nb(kb == q));
    if height(soft_b) > 0, soft_c.level(soft_b.level == q) = k; end
end
lv.cross = k + 1;
Rc.("L" + lv.cross + "_w_cross") = weight_on(mv);
lv.waves = k + 2;
Rc.("L" + lv.waves + "_w_waves") = weight_on(mv);
end

function w = weight_on(on)
% "1" where on, "" elsewhere.
w = strings(numel(on), 1);
w(on) = "1";
end

function k = level_of(v)
% Goal level of each column name (NaN for the other columns).
t = regexp(v, '^L(\d+)_', 'tokens', 'once');
k = NaN(size(v));
is = ~cellfun(@isempty, t);
k(is) = cellfun(@(x) str2double(x{1}), t(is));
end

function [k, name] = level_columns(R)
% Level and name (after L<k>_) of every goal column.
v = string(R.Properties.VariableNames);
k = level_of(v);
v = v(~isnan(k)); k = k(~isnan(k));
name = strings(size(v));
for q = 1:numel(v), name(q) = extractAfter(v(q), "L" + k(q) + "_"); end
end

function Rc = copy_level(Rc, R, from, to, names)
% Level from of R as level to of Rc.
for n = names
    Rc.("L" + to + "_" + n) = R.("L" + from + "_" + n);
end
end
