function P = build_ga_problem_rev1(app, radars, edges)
%build_ga_problem_rev1  GA problem from radars and required separations, with any-order switching.
%
%   P = build_ga_problem_rev1(app, radars, edges) builds the arrays the GA
%   works on.
%
%   radars  table, one row per radar record (a two-frequency radar is two
%           records, linked by its pair-offset edge): radar_id, moving
%           (logical), current_freq_mhz, candidates_mhz (cell; a fixed
%           radar has one candidate, its current frequency). Optional
%           radar_group: records with the same value are one radar (the
%           two records of a two-frequency radar); they switch together,
%           so no ghost copy links them (Nick, December 13, 2026).
%   edges   table of directed required separations: tx, rx (radar_id),
%           required_mhz (from the link budget CSV; no row means 0 MHz)
%
%   Any-order switching: each moving radar's current frequency becomes a
%   fixed ghost node, and every edge touching the radar is copied to its
%   ghost (never between a radar and its own ghost). A new frequency then
%   has to clear every other radar's current and new frequency.
%
%   Edges are folded per node pair to the larger of the two directions:
%   |f_a - f_b| >= max(required a->b, b->a) is the same test as checking
%   both directions. Pairs with no moving node can't change; they go to
%   P.fixed_edges and P.n_fixed_conflicts reports how many of them today's
%   plan already breaks.
%
%   P fields: radar_ids (the radar_id column), radar_group (group number
%   per radar row; each row its own group without the column), n_nodes, node_kind ("radar" or "ghost"), radar_of_node,
%   fixed_freq_mhz (NaN for moving nodes), moving_nodes (node index of each
%   GA column), candidates_mhz (cell, one per GA column), edges (node_a,
%   node_b, required_mhz; at least one end moving), fixed_edges (with
%   conflict flag), n_fixed_conflicts, inc_a and inc_b (sparse edge-by-
%   column incidence used by ga_fitness_rev1).
%
%   Built-ins: ismember, findgroups and splitapply (fold), sparse.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    radars table
    edges table
end

n = height(radars);
if numel(unique(radars.radar_id)) ~= n
    error("retune:gaProblem", "radar_id values must be unique.");
end
[ok_t, a] = ismember(edges.tx, radars.radar_id);
[ok_r, b] = ismember(edges.rx, radars.radar_id);
if ~all(ok_t & ok_r)
    error("retune:gaProblem", "%d edges name a radar that isn't in the radar table.", sum(~(ok_t & ok_r)));
end
if height(edges) == 0
    error("retune:gaProblem", "The edge table is empty; the GA needs at least one required separation.");
end
bad_req = ~isfinite(edges.required_mhz) | edges.required_mhz < 0;
if any(bad_req)
    error("retune:gaProblem", "%d edges have a NaN, infinite, or negative required separation.", sum(bad_req));
end
moving = logical(radars.moving);
for k = 1:n
    c = radars.candidates_mhz{k};
    if moving(k) && isempty(c)
        error("retune:gaProblem", "Moving radar %d has no candidate frequencies.", radars.radar_id(k));
    end
    if numel(unique(c)) ~= numel(c)
        error("retune:gaProblem", "Radar %d lists a candidate frequency more than once.", radars.radar_id(k));
    end
    if ~moving(k) && ~(isscalar(c) && c == radars.current_freq_mhz(k))
        error("retune:gaProblem", "Fixed radar %d must have one candidate, its current frequency.", radars.radar_id(k));
    end
end

if ismember("radar_group", radars.Properties.VariableNames)
    grp = findgroups(radars.radar_group);
else
    grp = (1:n)';
end

% Nodes: radars 1..n, then one ghost per moving radar.
mov = find(moving);
ghost_of = zeros(n, 1);
ghost_of(mov) = n + (1:numel(mov))';
n_nodes = n + numel(mov);
node_kind = [repmat("radar", n, 1); repmat("ghost", numel(mov), 1)];
radar_of_node = [(1:n)'; mov];
fixed_freq = NaN(n_nodes, 1);
fixed_freq(~moving) = radars.current_freq_mhz(~moving);
fixed_freq(n + (1:numel(mov))) = radars.current_freq_mhz(mov);

% Fold directed edges per unordered radar pair (largest requirement).
keep = a ~= b;
a = a(keep); b = b(keep); req = edges.required_mhz(keep);
lo = min(a, b); hi = max(a, b);
[g, glo, ghi] = findgroups(lo, hi);
greq = splitapply(@max, req, g);

% Ghost copies: replace each moving end by its ghost, one end or both.
na = glo; nb = ghi; nr = greq;
ea = [na; ghost_or_nan(ghost_of, na); na; ghost_or_nan(ghost_of, na)];
eb = [nb; nb; ghost_or_nan(ghost_of, nb); ghost_or_nan(ghost_of, nb)];
er = [nr; nr; nr; nr];
valid = ~isnan(ea) & ~isnan(eb);
ea = ea(valid); eb = eb(valid); er = er(valid);
% Records of one radar switch together: drop ghost copies between them.
node_grp = grp(radar_of_node);
same_radar_ghost = (ea > n | eb > n) & node_grp(ea) == node_grp(eb);
ea = ea(~same_radar_ghost); eb = eb(~same_radar_ghost); er = er(~same_radar_ghost);
% The first block always holds; copies hold only where the replaced end moves.
is_moving_node = false(n_nodes, 1);
is_moving_node(mov) = true;
ga = is_moving_node(ea) | is_moving_node(eb);
E = table(ea(ga), eb(ga), er(ga), VariableNames=["node_a", "node_b", "required_mhz"]);
FE = table(ea(~ga), eb(~ga), er(~ga), VariableNames=["node_a", "node_b", "required_mhz"]);
FE.conflict = abs(fixed_freq(FE.node_a) - fixed_freq(FE.node_b)) < FE.required_mhz;

% GA columns: one per moving radar node, in radar order.
col_of_node = zeros(n_nodes, 1);
col_of_node(mov) = 1:numel(mov);
ne = height(E);
ia = col_of_node(E.node_a);
ib = col_of_node(E.node_b);
inc_a = sparse(find(ia > 0), ia(ia > 0), 1, ne, numel(mov));
inc_b = sparse(find(ib > 0), ib(ib > 0), 1, ne, numel(mov));

P = struct(n_nodes=n_nodes, node_kind=node_kind, radar_of_node=radar_of_node, fixed_freq_mhz=fixed_freq, ...
    moving_nodes=mov, edges=E, fixed_edges=FE, n_fixed_conflicts=sum(FE.conflict), inc_a=inc_a, inc_b=inc_b);
P.candidates_mhz = radars.candidates_mhz(mov);   % a cell field set after struct(), which would expand it
P.radar_ids = radars.radar_id;                   % numeric or text, as given
P.radar_group = grp;                             % group number per radar row (records of one radar share it)
end

function out = ghost_or_nan(ghost_of, nodes)
out = ghost_of(nodes);
out(out == 0) = NaN;
end
