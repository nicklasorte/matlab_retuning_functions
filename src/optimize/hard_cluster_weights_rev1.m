function w = hard_cluster_weights_rev1(app, P, kind, opts)
%hard_cluster_weights_rev1  Node weights that put the hardest cluster of radars first.
%
%   w = hard_cluster_weights_rev1(app, P, kind) returns one weight per node
%   of P (build_ga_problem_rev1 or build_staged_problem_rev1), higher is
%   harder, for ga_order_rev1(..., weight="custom", node_weight=w). Only GA
%   rows with a required separation above 0 MHz count. A moving node's
%   band is the span of its candidates (max - min, MHz).
%
%   kind
%     "norm_delta_f"    sum over the node's rows of required separation
%                       over the band of the row's moving end (the
%                       narrower band when both move): 100 MHz needed in a
%                       100 MHz band counts 1, in 300 MHz one third
%     "clique_span"     the node's greedy clique (neighbors from the
%                       largest separation down, each joining only if it
%                       has a row to every member) needs at least
%                       max(largest separation, (members - 1) x smallest
%                       separation) MHz of band; weight = that over the
%                       narrowest member band. Above 1: no plan fits
%     "channels_left"   moving nodes: summed separation over (candidates
%                       that clear every node with one frequency, + 1);
%                       fixed radars and ghosts 0
%     "smallest_last"   remove the node with the smallest summed
%                       separation to the nodes left, again and again
%                       (ties: lowest node number); weight = removal index,
%                       so the densest core comes first
%     "heavy_component" rows at or above threshold_mhz form components;
%                       weight = the component's summed normalized
%                       separation (as norm_delta_f); nodes in no heavy
%                       row 0
%     "core"            1e6 for nodes in core_nodes (a known conflict core,
%                       such as the radars a plan had to keep), plus the
%                       summed separation
%     "history"         history_counts (how often each node was the first
%                       conflict in an earlier run)
%
%   Name-value options: threshold_mhz (50), core_nodes, history_counts.
%
%   Errors: retune:hardCluster.
%
%   Built-ins: accumarray, sparse, graph, conncomp.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    kind (1, 1) string
    opts.threshold_mhz (1, 1) double = 50
    opts.core_nodes (:, 1) double = zeros(0, 1)
    opts.history_counts (:, 1) double = zeros(0, 1)
end

nn = P.n_nodes;
E = P.edges(P.edges.required_mhz > 0, :);
a = E.node_a; b = E.node_b; r = E.required_mhz;
band = NaN(nn, 1);
for c = 1:numel(P.moving_nodes)    % one band per mover; built-ins considered: cellfun can't index two lists
    cc = P.candidates_mhz{c};
    band(P.moving_nodes(c)) = max(cc) - min(cc);
end
row_band = min(band(a), band(b));      % min ignores NaN: the moving end's band
sum_req = accumarray([a; b], [r; r], [nn 1]);

switch kind
    case "norm_delta_f"
        x = r ./ row_band;
        w = accumarray([a; b], [x; x], [nn 1]);
    case "clique_span"
        A = sparse([a; b], [b; a], [r; r], nn, nn);
        w = zeros(nn, 1);
        for v = 1:nn    % one greedy clique per node; built-ins considered: maxclique isn't in base MATLAB
            [nb, ~, rv] = find(A(:, v));
            if isempty(nb)
                continue
            end
            [~, o] = sort(rv, "descend");
            mem = v;
            for u = nb(o)'
                if all(A(u, mem) > 0)
                    mem(end + 1) = u; %#ok<AGROW> a few members
                end
            end
            S = full(A(mem, mem));
            pr = S(triu(true(numel(mem), numel(mem)), 1));
            span = max(max(pr), (numel(mem) - 1) * min(pr));
            bw = min(band(mem));
            if ~isnan(bw) && bw > 0
                w(v) = span / bw;
            end
        end
    case "channels_left"
        w = zeros(nn, 1);
        fixed = ~isnan(P.fixed_freq_mhz);
        for c = 1:numel(P.moving_nodes)    % one mover at a time; built-ins considered: implicit expansion per mover
            m = P.moving_nodes(c);
            k = (a == m & fixed(b)) | (b == m & fixed(a));
            other = b(k);
            other(b(k) == m) = a(k & b == m);
            cc = P.candidates_mhz{c}(:);
            ok = all(abs(cc - P.fixed_freq_mhz(other)') >= r(k)', 2);
            w(m) = sum_req(m) / (nnz(ok) + 1);
        end
    case "smallest_last"
        A = sparse([a; b], [b; a], [r; r], nn, nn);
        deg = full(sum(A, 2));
        alive = true(nn, 1);
        w = zeros(nn, 1);
        for k = 1:nn    % peel one node per pass; built-ins considered: no weighted degeneracy built-in
            d = deg;
            d(~alive) = Inf;
            [~, v] = min(d);
            w(v) = k;
            alive(v) = false;
            deg = deg - full(A(:, v));
        end
    case "heavy_component"
        h = r >= opts.threshold_mhz;
        w = zeros(nn, 1);
        if any(h)
            G = graph(a(h), b(h), ones(nnz(h), 1), nn);
            comp = conncomp(G)';
            x = r(h) ./ row_band(h);
            score = accumarray(comp(a(h)), x, [max(comp) 1]);
            touched = accumarray([a(h); b(h)], 1, [nn 1]) > 0;
            w(touched) = score(comp(touched));
        end
    case "core"
        w = sum_req;
        w(opts.core_nodes) = w(opts.core_nodes) + 1e6;
    case "history"
        if numel(opts.history_counts) ~= nn
            error("retune:hardCluster", "history_counts needs one value per node (%d).", nn);
        end
        w = opts.history_counts(:);
    otherwise
        error("retune:hardCluster", "Unknown kind %s.", kind);
end
end
