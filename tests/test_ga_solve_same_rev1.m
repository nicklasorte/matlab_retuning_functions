classdef test_ga_solve_same_rev1 < matlab.unittest.TestCase
    %TEST_GA_SOLVE_SAME_REV1 ga_solve_rev1 gives the same plan, conflict
    %   count, generation count, and population size as the GA as first
    %   written (kept below as reference_ga), seed for seed, on made-up
    %   random problems. Faster scoring must not change a run.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function P = random_problem(seed)
            % 6 to 30 radars, most moving, 3 to 20 candidates each, and
            % enough separations that many problems keep conflicts.
            s = RandStream("mrg32k3a", Seed=seed);
            n = randi(s, [6 30]);
            ids = "R" + (1:n)';
            moving = rand(s, n, 1) < 0.7;
            moving(1:2) = true;
            if mod(seed, 5) == 0
                moving(:) = true;                   % no fixed radar (ghosts are still fixed nodes)
            end
            grid = (2800:2800 + randi(s, [8 30]))';
            cur = 2700 + randi(s, [0 60], n, 1);
            cand = cell(n, 1);
            for k = 1:n
                if moving(k)
                    cand{k} = grid(sort(randperm(s, numel(grid), randi(s, [3 min(20, numel(grid))])), "descend"));
                else
                    cur(k) = grid(randi(s, numel(grid)));
                    cand{k} = cur(k);
                end
            end
            radars = table(ids, moving, cur, cand, VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            ne = randi(s, [n 5 * n]);
            a = randi(s, n, ne, 1);
            b = randi(s, n, ne, 1);
            keep = a ~= b;
            req = randi(s, [0 12], ne, 1);
            E = table(ids(a(keep)), ids(b(keep)), req(keep), VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
        end
    end

    methods (Test)
        function sameAsReference(testCase)
            n_solved = 0;
            n_not = 0;
            for seed = 1:60
                P = test_ga_solve_same_rev1.random_problem(seed);
                % Small sizes so the population doubles and restarts within
                % 150 generations.
                o = struct(pop_size=4, max_pop_size=16, max_no_change=10, max_generations=150, seed=seed, explore=0.2);
                R = reference_ga(P, o);
                S = ga_solve_rev1([], P, pop_size=o.pop_size, max_pop_size=o.max_pop_size, max_no_change=o.max_no_change, ...
                    max_generations=o.max_generations, seed=o.seed, explore=o.explore);
                tag = sprintf("seed %d", seed);
                testCase.verifyEqual(S.status, R.status, tag);
                testCase.verifyEqual(S.plan_index, R.plan_index, tag);
                testCase.verifyEqual(S.plan_mhz, R.plan_mhz, tag);
                testCase.verifyEqual(S.n_conflicts, R.n_conflicts, tag);
                testCase.verifyEqual(S.generations, R.generations, tag);
                testCase.verifyEqual(S.pop_size, R.pop_size, tag);
                n_solved = n_solved + (R.status == "solved");
                n_not = n_not + (R.status == "not_solved");
            end
            % The random problems must exercise both endings.
            testCase.verifyGreaterThan(n_solved, 5);
            testCase.verifyGreaterThan(n_not, 5);
        end
    end
end

function S = reference_ga(P, o)
% ga_solve_rev1 as first written (every plan scored on every edge each generation).
rs = RandStream("mrg32k3a", Seed=o.seed);
n = numel(P.moving_nodes);
n_cand = cellfun(@numel, P.candidates_mhz(:))';
if n == 0
    S = struct(status="solved", plan_mhz=zeros(0, 1), plan_index=zeros(1, 0), n_conflicts=0, ...
        generations=0, pop_size=o.pop_size, seed=o.seed);
    return
end
% Edges at each moving radar: the other node and the required separation.
col_of = zeros(P.n_nodes, 1);
col_of(P.moving_nodes) = 1:n;
E = P.edges;
nbr = cell(n, 1);
for k = 1:n    % adjacency per radar; built-ins considered: logical indexing per radar is clear and cheap here
    ia = col_of(E.node_a) == k;
    ib = col_of(E.node_b) == k;
    nbr{k} = [[E.node_b(ia); E.node_a(ib)], [E.required_mhz(ia); E.required_mhz(ib)]];
end
F0 = P.fixed_freq_mhz(:);
pop_size = o.pop_size;
pop = ref_draw(rs, n_cand, pop_size);
best = Inf;
stall = 0;
gen = 0;
while gen < o.max_generations
    gen = gen + 1;
    [~, n_conf] = ga_fitness_rev1([], P, pop);
    score = sum(n_conf, 2);
    [score, order] = sort(score);
    pop = pop(order, :);
    n_conf = n_conf(order, :);
    if score(1) == 0
        best = 0;
        break
    end
    if score(1) < best
        best = score(1);
        stall = 0;
    else
        stall = stall + 1;
    end
    if stall >= o.max_no_change
        stall = 0;
        if pop_size >= o.max_pop_size
            % Stuck at the largest size: keep the best plan and restart the
            % rest from fresh random plans (the old GA had no way out).
            pop = [pop(1, :); ref_draw(rs, n_cand, pop_size - 1)];
            continue
        end
        pop_size = min(2 * pop_size, o.max_pop_size);
    end
    % Keep the better half; mutated copies of it fill the rest.
    keep = max(1, floor(pop_size / 2));
    parents = pop(1:keep, :);
    conf = n_conf(1:keep, :) > 0;
    n_child = pop_size - keep;
    kids = zeros(n_child, n);
    for c = 1:n_child    % one copy at a time; built-ins considered: vectorizing the 1-3 picks per copy gains little at these sizes
        p = randi(rs, keep);
        kid = parents(p, :);
        cols = find(conf(p, :));
        if isempty(cols)
            cols = 1:n;
        end
        m = min(numel(cols), randi(rs, 3));
        pick = cols(randperm(rs, numel(cols), m));
        for k = pick
            if rand(rs) < o.explore || isempty(nbr{k})
                kid(k) = randi(rs, n_cand(k));
            else
                F = F0;
                for q = 1:n    % the plan's frequencies; built-ins considered: arrayfun is slower
                    F(P.moving_nodes(q)) = P.candidates_mhz{q}(kid(q));
                end
                cand = P.candidates_mhz{k}(:);
                bad = sum(abs(cand - F(nbr{k}(:, 1))') < nbr{k}(:, 2)', 2);
                best_c = find(bad == min(bad));
                kid(k) = best_c(randi(rs, numel(best_c)));
            end
        end
        kids(c, :) = kid;
    end
    pop = [parents; kids];
end
plan_index = pop(1, :);
plan_mhz = zeros(n, 1);
for k = 1:n
    plan_mhz(k) = P.candidates_mhz{k}(plan_index(k));
end
F = P.fixed_freq_mhz(:);
F(P.moving_nodes) = plan_mhz;
nc = nnz(abs(F(P.edges.node_a) - F(P.edges.node_b)) < P.edges.required_mhz);    % conflicting edges
if ~isfinite(best) || best > 0
    status = "not_solved";
else
    status = "solved";
end
S = struct(status=status, plan_mhz=plan_mhz, plan_index=plan_index, n_conflicts=nc, ...
    generations=gen, pop_size=pop_size, seed=o.seed);
end

function pop = ref_draw(rs, n_cand, m)
pop = zeros(m, numel(n_cand));
for k = 1:numel(n_cand)
    pop(:, k) = randi(rs, n_cand(k), m, 1);
end
end
