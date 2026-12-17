function [W, S, rules] = switch_waves_rev1(app, plan, E, opts)
%switch_waves_rev1  Group a plan's switch order into waves of radars that retune in any order.
%
%   [W, S, rules] = switch_waves_rev1(app, plan, E, Name=Value) reads a
%   finished plan and its separation rows and returns the fewest waves: a
%   radar in wave k retunes after every radar in wave k - 1 finishes, and
%   radars in one wave retune in any order, or all at once.
%
%   A record moves when its new frequency differs from its current one and
%   it isn't released. Records of one radar (radar_group) switch together.
%   Radar q must switch after radar p (a rule p -> q) when a moving record
%   of q has a new frequency less than r from the current frequency of a
%   moving record of p, r the larger of the two directed rows for that
%   record pair. A wave is 1 + the largest wave among the radars a radar
%   must follow (longest-path layering), which is the longest chain of
%   rules: no grouping of the plan into any-order waves has fewer.
%
%   plan: radar_id, radar_group, current_freq_mhz, new_freq_mhz, and
%   optionally released (0/1), step, agency, family.
%   E: directed rows tx, rx, required_mhz (or a, b, required_mhz).
%
%   Name-value arguments:
%     margin       table a, b, soft_mhz, met: the met rows (met = 1) are
%                  rules too, since the margin holds during the switch
%     phase_order  true: every lower-step radar switches before any
%                  higher-step radar (default false: mixed waves)
%
%   W: one row per plan record: radar_id, radar_group, moving,
%   switch_wave (NaN when not moving), switch_cluster (0 for a radar with
%   no rule; otherwise radars joined by rules share a number), n_before
%   and n_after (rules into and out of its radar).
%   S: waves, wave_sizes (radars per wave), radars_moving, free_radars,
%   rules, forced_pairs (radar pairs ordered directly or through a chain),
%   clusters, largest_cluster, cross_agency_rules (rules whose two radars
%   have different agencies; 0 without an agency column).
%   rules: one row per rule between two radars: from_radar, to_radar (the
%   record pair that set it), from_group, to_group, r_mhz, kind
%   (link_budget or margin), from_agency, to_agency.
%
%   Errors: retune:switchWaves (a cycle of rules: the plan has no order).
%
%   Built-ins: digraph, toposort, isdag, conncomp, transclosure, indegree,
%   outdegree, findgroups; the longest path is a loop over toposort order
%   (no built-in longest path for a DAG).
arguments
    app %#ok<INUSA> headless-first signature
    plan table
    E table
    opts.margin table = table()
    opts.phase_order (1, 1) logical = false
end
n = height(plan);
id = string(plan.radar_id);
grp = string(plan.radar_group);
cur = double(plan.current_freq_mhz);
new = double(plan.new_freq_mhz);
rel = false(n, 1);
if ismember("released", string(plan.Properties.VariableNames))
    rel = double(plan.released) == 1;
end
step = ones(n, 1);
if ismember("step", string(plan.Properties.VariableNames))
    step = double(plan.step);
end
ag = strings(n, 1);
has_ag = ismember("agency", string(plan.Properties.VariableNames));
if has_ag
    ag = string(plan.agency);
    ag(ismissing(ag)) = "";
end
moving = new ~= cur & ~rel & isfinite(new);

% Rows: the larger directed row per record pair, then the met margin rows.
[a, b, r] = row_triplets(E);
kind = repmat("link_budget", numel(r), 1);
if height(opts.margin) > 0
    Mt = opts.margin(double(opts.margin.met) == 1, :);
    a = [a; string(Mt.a)]; b = [b; string(Mt.b)]; r = [r; double(Mt.soft_mhz)];
    kind = [kind; repmat("margin", height(Mt), 1)];
end
[ia, ok_a] = lookup(a, id); [ib, ok_b] = lookup(b, id);
keep = ok_a & ok_b & r > 0;
ia = ia(keep); ib = ib(keep); r = r(keep); kind = kind(keep);
lo = min(ia, ib); hi = max(ia, ib);
if isempty(lo)
    lo_u = zeros(0, 1); hi_u = zeros(0, 1); r_max = zeros(0, 1); kind_u = strings(0, 1);
else
    [gk, lo_u, hi_u] = findgroups(lo, hi);
    r_max = splitapply(@max, r, gk);
    kind_u = splitapply(@(k, rr) k(find(rr == max(rr), 1)), kind, r, gk);    % the kind of the row that sets r
end

% Radars that move: one node per radar group.
[ug, ~, gi] = unique(grp);
g_moving = accumarray(gi, double(moving), [numel(ug), 1], @max) > 0;
nodes = find(g_moving);
node_of = zeros(numel(ug), 1);
node_of(nodes) = 1:numel(nodes);

% Rules between moving radars.
from = zeros(0, 1); to = zeros(0, 1); rr = zeros(0, 1); fr = zeros(0, 1); tr = zeros(0, 1); kk = strings(0, 1);
x = lo_u; y = hi_u;
both = moving(x) & moving(y) & gi(x) ~= gi(y);
x = x(both); y = y(both); rx = r_max(both); kx = kind_u(both);
tol = 1e-9;
c1 = abs(new(y) - cur(x)) < rx - tol;    % y's new within r of x's current: x first
c2 = abs(new(x) - cur(y)) < rx - tol;    % x's new within r of y's current: y first
from = [from; gi(x(c1)); gi(y(c2))];
to = [to; gi(y(c1)); gi(x(c2))];
fr = [fr; x(c1); y(c2)]; tr = [tr; y(c1); x(c2)];
rr = [rr; rx(c1); rx(c2)]; kk = [kk; kx(c1); kx(c2)];
[~, first] = unique([from, to], "rows", "stable");    % one rule per radar pair
from = from(first); to = to(first); fr = fr(first); tr = tr(first); rr = rr(first); kk = kk(first);

G = digraph(node_of(from), node_of(to), [], numel(nodes));
if ~isdag(G)
    error("retune:switchWaves", "The plan's rules form a cycle: no switch order exists.");
end
gstep = accumarray(gi(moving), step(moving), [numel(ug), 1], @min);
wave_n = zeros(numel(nodes), 1);
ord = toposort(G);
if opts.phase_order
    % every lower step before any higher step: steps in order, each layered
    % on top of the last wave of the steps before it
    s_n = gstep(nodes);
    if any(s_n(node_of(from)) > s_n(node_of(to)))
        error("retune:switchWaves", "A rule asks a higher step to switch before a lower step.");
    end
    base = 0;
    for s = unique(s_n)'
        in_s = ord(s_n(ord) == s);
        for v = in_s
            p = predecessors(G, v);
            p = p(s_n(p) == s);
            wave_n(v) = base + 1 + max([0; wave_n(p) - base]);
        end
        base = max([base; wave_n(in_s)]);
    end
else
    for v = ord
        p = predecessors(G, v);
        wave_n(v) = 1 + max([0; wave_n(p)]);
    end
end

% Clusters: radars joined by rules (weakly connected); 0 for a free radar.
cc = conncomp(G, Type="weak");
deg = indegree(G) + outdegree(G);
csize = accumarray(cc(:), 1);
cl = zeros(numel(nodes), 1);
joined = csize(cc) > 1;
[~, ~, cl(joined)] = unique(cc(joined));
TC = transclosure(G);

W = table(id, grp, moving, NaN(n, 1), zeros(n, 1), zeros(n, 1), zeros(n, 1), ...
    VariableNames=["radar_id", "radar_group", "moving", "switch_wave", "switch_cluster", "n_before", "n_after"]);
on = g_moving(gi);
W.switch_wave(on) = wave_n(node_of(gi(on)));
W.switch_wave(~moving) = NaN;    % a staying record of a moving radar has no change of its own
W.switch_cluster(on) = cl(node_of(gi(on)));
ind = indegree(G); outd = outdegree(G);
W.n_before(on) = ind(node_of(gi(on)));
W.n_after(on) = outd(node_of(gi(on)));

g_ag = strings(numel(ug), 1);
[~, firstrec] = unique(gi, "stable");
g_ag(gi(firstrec)) = ag(firstrec);
rules = table(id(fr), id(tr), ug(from), ug(to), rr, kk, g_ag(from), g_ag(to), ...
    VariableNames=["from_radar", "to_radar", "from_group", "to_group", "r_mhz", "kind", "from_agency", "to_agency"]);
ws = accumarray(max(wave_n, 1), 1)';
if isempty(nodes), ws = zeros(1, 0); end
S = struct(waves=max([0; wave_n]), wave_sizes=ws, radars_moving=numel(nodes), free_radars=nnz(deg == 0), ...
    rules=height(rules), forced_pairs=numedges(TC), clusters=nnz(csize > 1), largest_cluster=max([0; csize(csize > 1)]), ...
    cross_agency_rules=nnz(has_ag & rules.from_agency ~= rules.to_agency & rules.from_agency ~= "" & rules.to_agency ~= ""));
end

function [a, b, r] = row_triplets(E)
% Directed rows as record names and separations (columns tx, rx or a, b).
v = string(E.Properties.VariableNames);
if all(ismember(["tx", "rx"], v))
    a = string(E.tx); b = string(E.rx);
elseif all(ismember(["a", "b"], v))
    a = string(E.a); b = string(E.b);
else
    error("retune:switchWaves", "Rows need columns tx, rx or a, b, and required_mhz.");
end
r = double(E.required_mhz);
a = a(:); b = b(:); r = r(:);
end

function [ix, ok] = lookup(names, id)
[ok, ix] = ismember(names, id);
end
