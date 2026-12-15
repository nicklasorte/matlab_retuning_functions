classdef test_solve_exact_order_rev1 < matlab.unittest.TestCase
    %TEST_SOLVE_EXACT_ORDER_REV1 solve_exact_rev1 gives the same answer,
    %   plan, and node count as the search as first written (kept below as
    %   reference_solve), on made-up random problems. A faster search must
    %   not change which plan is found or where the node limit falls.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function P = random_problem(seed)
            % 5 to 16 radars, most moving, candidates in falling or rising
            % order on a 1 or 2.5 MHz grid, and enough tight separations
            % that some problems have no plan.
            s = RandStream("mrg32k3a", Seed=seed);
            n = randi(s, [5 16]);
            ids = "R" + (1:n)';
            moving = rand(s, n, 1) < 0.75;
            moving(1:2) = true;
            step_mhz = 1 + 1.5 * (mod(seed, 4) == 0);
            grid = (2800:step_mhz:2800 + step_mhz * randi(s, [6 14]))';
            cur = 2700 + randi(s, [0 60], n, 1);
            cand = cell(n, 1);
            for k = 1:n
                if moving(k)
                    c = grid(sort(randperm(s, numel(grid), randi(s, [2 numel(grid)]))));
                    if mod(seed, 2) == 0
                        c = flip(c);
                    end
                    cand{k} = c;
                else
                    cur(k) = grid(randi(s, numel(grid)));
                    cand{k} = cur(k);
                end
            end
            radars = table(ids, moving, cur, cand, VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            ne = randi(s, [n 4 * n]);
            a = randi(s, n, ne, 1);
            b = randi(s, n, ne, 1);
            keep = a ~= b;
            req = step_mhz * randi(s, [0 5], ne, 1);
            E = table(ids(a(keep)), ids(b(keep)), req(keep), VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
        end
    end

    methods (Test)
        function sameAsReference(testCase)
            n_status = struct(solved=0, infeasible=0, limit=0);
            for seed = 1:150
                P = test_solve_exact_order_rev1.random_problem(seed);
                for max_nodes = [1e7 40 6]
                    R = reference_solve(P, max_nodes);
                    S = solve_exact_rev1([], P, max_nodes=max_nodes);
                    tag = sprintf("seed %d, max_nodes %g", seed, max_nodes);
                    testCase.verifyEqual(S.status, R.status, tag);
                    testCase.verifyEqual(S.plan_mhz, R.plan_mhz, tag);
                    testCase.verifyEqual(S.components.n_search_nodes, R.components.n_search_nodes, tag);
                    testCase.verifyEqual(S.components.status, R.components.status, tag);
                    testCase.verifyEqual(S.core_radar_ids, R.core_radar_ids, tag);
                    testCase.verifyEqual(S.core_exact, R.core_exact, tag);
                    testCase.verifyEqual(S.domain_size, R.domain_size, tag);
                    n_status.(R.status) = n_status.(R.status) + 1;
                end
            end
            % The random problems must exercise all three answers.
            testCase.verifyGreaterThan(n_status.solved, 20);
            testCase.verifyGreaterThan(n_status.infeasible, 20);
            testCase.verifyGreaterThan(n_status.limit, 5);
        end

        function filterLimitKeepsTheMover(testCase)
            % X, Y, Z need 30 MHz from each other in 2800-2840 MHz: no
            % plan, and any two fit, so the smallest set is X, Y, Z. W
            % needs 1 MHz from X and isn't part of the conflict.
            %   Default: dropping W leaves X, Y, Z, proven to have no plan,
            %   so W leaves the set. Set: X, Y, Z; core_exact true.
            %   filter_max_nodes = 1: that proof needs more than one
            %   assignment, so the search stops at its limit and W stays,
            %   as a mover does when a search stops at max_nodes. Set:
            %   W, X, Y, Z; core_exact false.
            n = 4;
            ids = ["W"; "X"; "Y"; "Z"];
            cand = repmat({(2800:2840)'}, n, 1);
            radars = table(ids, true(n, 1), repmat(2700, n, 1), cand, VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(["X"; "Y"; "X"; "W"], ["Y"; "Z"; "Z"; "X"], [30; 30; 30; 1], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "infeasible");
            testCase.verifyEqual(sort(S.core_radar_ids), ["X"; "Y"; "Z"]);
            testCase.verifyTrue(S.core_exact);
            S1 = solve_exact_rev1([], P, filter_max_nodes=1);
            testCase.verifyEqual(S1.status, "infeasible");
            testCase.verifyEqual(sort(S1.core_radar_ids), ["W"; "X"; "Y"; "Z"]);
            testCase.verifyFalse(S1.core_exact);
            % A limit at or above max_nodes changes nothing.
            for seed = 1:60
                Pr = test_solve_exact_order_rev1.random_problem(seed);
                R = reference_solve(Pr, 1e7);
                S2 = solve_exact_rev1([], Pr, filter_max_nodes=1e9);
                testCase.verifyEqual(S2.core_radar_ids, R.core_radar_ids);
                testCase.verifyEqual(S2.core_exact, R.core_exact);
            end
        end

        function noCandidateMoverIsItsOwnSet(testCase)
            % A is fixed at 2820 MHz and B needs 50 MHz from it: B has no
            % candidate in 2800-2840 MHz. C and D (5 MHz apart, 1 MHz from
            % B) have a plan. The set is B alone, found without a filter
            % search: filter_max_nodes = 1 gives the same set, exact.
            ids = ["A"; "B"; "C"; "D"];
            moving = [false; true; true; true];
            cand = {2820; (2800:2840)'; (2800:2840)'; (2800:2840)'};
            radars = table(ids, moving, [2820; 2700; 2700; 2700], cand, VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(["A"; "B"; "B"; "C"], ["B"; "C"; "D"; "D"], [50; 1; 1; 5], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            for lim = [Inf 1]
                S = solve_exact_rev1([], P, filter_max_nodes=lim);
                testCase.verifyEqual(S.status, "infeasible");
                testCase.verifyEqual(S.core_radar_ids, "B");
            end
        end

        function noCoreStopsAtTheFirstGroup(testCase)
            % find_core = false: same status, no set, core_exact false.
            n_inf = 0;
            for seed = 1:150
                P = test_solve_exact_order_rev1.random_problem(seed);
                R = reference_solve(P, 1e7);
                S = solve_exact_rev1([], P, find_core=false);
                testCase.verifyEqual(S.status, R.status);
                if R.status == "infeasible"
                    n_inf = n_inf + 1;
                    testCase.verifyEmpty(S.core_radar_ids);
                    testCase.verifyFalse(S.core_exact);
                else
                    testCase.verifyEqual(S.plan_mhz, R.plan_mhz);
                end
            end
            testCase.verifyGreaterThan(n_inf, 20);
        end
    end
end

function S = reference_solve(P, max_nodes)
% solve_exact_rev1 as first written (recursive search, one search per filter step).
mv = P.moving_nodes(:);
n = numel(mv);
col_of = zeros(P.n_nodes, 1);
col_of(mv) = 1:n;
ids = P.radar_ids(P.radar_of_node(mv));
ids = string(ids(:));
E = P.edges;
ka = col_of(E.node_a);
kb = col_of(E.node_b);

% 1. Prune against fixed-frequency nodes.
cand = cell(n, 1);
for k = 1:n    % one candidate list per mover; built-ins considered: lists differ in length
    c = P.candidates_mhz{k}(:);
    keep = true(size(c));
    sa = find(ka == k & kb == 0);
    sb = find(kb == k & ka == 0);
    other = [E.node_b(sa); E.node_a(sb)];
    req = [E.required_mhz(sa); E.required_mhz(sb)];
    if ~isempty(other)
        keep = all(abs(c - P.fixed_freq_mhz(other)') >= req', 2);
    end
    cand{k} = c(keep);
end
domain_size = cellfun(@numel, cand);

% Mover-to-mover edges as neighbor lists.
both = ka > 0 & kb > 0;
pa = ka(both);
pb = kb(both);
pr = E.required_mhz(both);
nbr = cell(n, 1);
for k = 1:n    % adjacency per mover; built-ins considered: graph doesn't carry a per-edge value lookup this simply
    s1 = pa == k;
    s2 = pb == k;
    nbr{k} = [[pb(s1); pa(s2)], [pr(s1); pr(s2)]];
end

% 2. Groups.
G = graph(pa, pb, [], n);
comp = conncomp(G)';
nc = max([comp; 0]);
plan = NaN(n, 1);
st = strings(nc, 1);
nodes_used = zeros(nc, 1);
core = strings(0, 1);
core_exact = true;
t0 = tic;
lim = struct(max_nodes=max_nodes, max_seconds=600, t0=t0);
for g = 1:nc
    cols = find(comp == g);
    [res, vals, nn] = ref_search(cols, cand, nbr, lim);
    nodes_used(g) = nn;
    st(g) = res;
    if res == "solved"
        plan(cols) = vals;
    elseif res == "infeasible"
        % 4. Deletion filter.
        keep_cols = cols;
        for c = cols'
            trial = setdiff(keep_cols, c);
            if isempty(trial)
                continue
            end
            r2 = ref_search(trial, cand, nbr, lim);
            if r2 == "infeasible"
                keep_cols = trial;
            elseif r2 == "limit"
                core_exact = false;
            end
        end
        core = [core; ids(keep_cols)]; %#ok<AGROW> one block per infeasible group
    end
end

if any(st == "infeasible")
    status = "infeasible";
elseif any(st == "limit")
    status = "limit";
else
    status = "solved";
end
names = strings(nc, 1);
n_cols = zeros(nc, 1);
for g = 1:nc
    names(g) = strjoin(ids(comp == g), ", ");
    n_cols(g) = nnz(comp == g);
end
S = struct(status=status, plan_mhz=plan, domain_size=domain_size, ...
    components=table((1:nc)', n_cols, st, nodes_used, names, ...
    VariableNames=["component", "n_cols", "status", "n_search_nodes", "radar_ids"]), ...
    core_radar_ids=core, core_exact=core_exact);
end

function [res, vals, nodes] = ref_search(cols, cand, nbr, lim)
% Depth-first search over the movers in cols (indexes into cand).
in_set = false(numel(cand), 1);
in_set(cols) = true;
dom = cell(numel(cand), 1);
for c = cols'
    dom{c} = true(numel(cand{c}), 1);
    if ~any(dom{c})
        res = "infeasible";
        vals = [];
        nodes = 0;
        return
    end
end
assigned = NaN(numel(cand), 1);
nodes = 0;
[ok, assigned, nodes, hit] = ref_dfs(assigned, dom, nodes);
if hit
    res = "limit";
    vals = [];
elseif ok
    res = "solved";
    vals = assigned(cols);
else
    res = "infeasible";
    vals = [];
end

    function [ok, a, nodes, hit] = ref_dfs(a, d, nodes)
        hit = false;
        free = cols(isnan(a(cols)));
        if isempty(free)
            ok = true;
            return
        end
        cnt = cellfun(@nnz, d(free));
        [~, i] = min(cnt);
        v = free(i);
        vals_v = cand{v}(d{v});
        for x = vals_v'
            nodes = nodes + 1;
            if nodes > lim.max_nodes || toc(lim.t0) > lim.max_seconds
                ok = false;
                hit = true;
                return
            end
            d2 = d;
            dead = false;
            nb = nbr{v};
            for q = 1:size(nb, 1)
                u = nb(q, 1);
                if ~in_set(u) || ~isnan(a(u))
                    continue
                end
                d2{u} = d2{u} & abs(cand{u} - x) >= nb(q, 2);
                if ~any(d2{u})
                    dead = true;
                    break
                end
            end
            if dead
                continue
            end
            a2 = a;
            a2(v) = x;
            [ok, a3, nodes, hit] = ref_dfs(a2, d2, nodes);
            if ok
                a = a3;
                return
            end
            if hit
                return
            end
        end
        ok = false;
    end
end
