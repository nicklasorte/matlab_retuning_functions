function O = ga_order_rev1(app, P, opts)
%ga_order_rev1  Node order, check groups, and candidate lists for the GA.
%
%   O = ga_order_rev1(app, P) takes a problem from build_ga_problem_rev1
%   and returns the node order and constraint layout that Nick's MATLAB GA
%   uses (weight_idx_cut_deltaF_rev3 and sort_deltaF_rows_while_fit_rev2),
%   as arrays:
%
%   - GA nodes are the nodes in at least one GA edge with a required
%     separation above 0 MHz.
%   - Node order: by weight, highest first. Ties keep alphabetical order
%     of the node names (M mover, F fixed, G ghost, then the radar row as
%     %04d), which is the old code's stable sort after unique. Option
%     weight (name-value):
%       "links" (default)  distinct neighbors plus the node itself, as
%                          weight_idx_cut_deltaF_rev3 does
%       "sum_delta_f"      the sum of the node's required separations
%                          (MHz, the larger direction of each pair) to
%                          every neighbor, as link_weight_rev3 does
%       "pair_delta_f"     pairs from the largest required separation
%                          down; a pair's nodes join the order the first
%                          time they appear (alphabetical within one
%                          separation), as weight_idx_cut_deltaF_node_add_rev5
%                          does. Weight: the node's largest separation
%       "custom"           node_weight (one per node of P, higher first),
%                          for example from hard_cluster_weights_rev1
%   - Each edge sits in the group of its earlier node (first) and the
%     groups are walked in node order; inside a group, edges are sorted by
%     the later node's position (second). That is the old check order.
%   - v is the node in the old row's column 1: the mover when one end
%     moves, the earlier node when both move. With one conflicting row it
%     is the node the first mutation moves.
%   - cand{k} lists node k's candidate frequencies high to low (fixed
%     radars and ghosts: their one frequency).
%
%   O fields: n, order (node index per position), weight (per position),
%   weight_kind, pos (position per node,
%   0 if not in the GA), name, first, second, req, v (node indexes, one per
%   edge in check order), grp_start, grp_end (edge range per position;
%   start > end for an empty group), cand.
%
%   Errors: retune:gaOrder (no GA edge).
%
%   Built-ins: unique, sort (stable), accumarray, sortrows, compose.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    opts.weight (1, 1) string = "links"
    opts.node_weight (:, 1) double = zeros(0, 1)
end
if ~ismember(opts.weight, ["links", "sum_delta_f", "pair_delta_f", "custom"])
    error("retune:gaOrder", "weight must be ""links"", ""sum_delta_f"", ""pair_delta_f"", or ""custom""; got %s.", opts.weight);
end
if opts.weight == "custom" && numel(opts.node_weight) ~= P.n_nodes
    error("retune:gaOrder", "node_weight needs one value per node (%d).", P.n_nodes);
end

E = P.edges(P.edges.required_mhz > 0, :);
if isempty(E)
    error("retune:gaOrder", "No GA edge has a required separation above 0 MHz.");
end
nn = P.n_nodes;
is_mov = false(nn, 1);
is_mov(P.moving_nodes) = true;
letter = repmat("F", nn, 1);
letter(is_mov) = "M";
letter(P.node_kind == "ghost") = "G";
all_names = letter + compose("%04d", P.radar_of_node);

a = E.node_a; b = E.node_b;
nodes = unique([a; b]);
[~, alpha] = sort(all_names(nodes));               % alphabetical, as unique returns them
cand_nodes = nodes(alpha);
switch opts.weight
    case "links"
        w = accumarray([a; b], 1, [nn 1]) + 1;     % one edge per node pair, plus the node itself
    case "sum_delta_f"
        w = accumarray([a; b], [E.required_mhz; E.required_mhz], [nn 1]);   % folded: one row per pair, larger direction
    case "custom"
        w = opts.node_weight(:);
    otherwise    % pair_delta_f
        w = accumarray([a; b], [E.required_mhz; E.required_mhz], [nn 1], @max);
end
if opts.weight == "pair_delta_f"
    % Separation levels from the largest down; inside a level, nodes in
    % alphabetical order; keep each node's first appearance.
    % Built-ins considered: unique "stable" keeps first appearances.
    lv = sort(unique(E.required_mhz), "descend");
    seq = zeros(0, 1);
    for L = lv'    % a few levels; built-ins considered: one sort can't order levels and names together
        at = unique([a(E.required_mhz == L); b(E.required_mhz == L)]);
        [~, ia] = sort(all_names(at));
        seq = [seq; at(ia)]; %#ok<AGROW> one block per level
    end
    order = unique(seq, "stable");
else
    [~, by_w] = sort(w(cand_nodes), "descend");    % sort is stable
    order = cand_nodes(by_w);
end
n = numel(order);
pos = zeros(nn, 1);
pos(order) = 1:n;

earlier = pos(a) < pos(b);
first = b; first(earlier) = a(earlier);
second = a; second(earlier) = b(earlier);
v = first;
only_a = is_mov(a) & ~is_mov(b);
only_b = is_mov(b) & ~is_mov(a);
v(only_a) = a(only_a);
v(only_b) = b(only_b);
[~, srt] = sortrows([pos(first), pos(second)]);
first = first(srt); second = second(srt); v = v(srt); req = E.required_mhz(srt);

cnt = accumarray(pos(first), 1, [n 1]);
grp_end = cumsum(cnt);
grp_start = grp_end - cnt + 1;

cand = cell(n, 1);
col_of = zeros(nn, 1);
col_of(P.moving_nodes) = 1:numel(P.moving_nodes);
for k = 1:n    % one list per node; built-ins considered: cellfun needs the same branch per element
    i = order(k);
    if is_mov(i)
        cand{k} = sort(P.candidates_mhz{col_of(i)}(:), "descend");
    else
        cand{k} = P.fixed_freq_mhz(i);
    end
end

O = struct(n=n, order=order, weight=w(order), weight_kind=opts.weight, pos=pos, name=all_names(order), first=first, second=second, req=req, v=v, ...
    grp_start=grp_start, grp_end=grp_end);
O.cand = cand;                                     % a cell field set after struct(), which would expand it
end
