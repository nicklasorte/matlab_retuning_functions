classdef test_ga_expand_rev1 < matlab.unittest.TestCase
    %TEST_GA_EXPAND_REV1 Expanding-node GA (Nick's rev4/rev11 method) with
    %   either node weight. Planted-solution and planted-infeasible
    %   problems, as CLAUDE.md requires. Made-up radars; movers' current
    %   frequencies at 2700 MHz don't bind the 2800-2840 MHz candidates.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function P = problem(ids, edges)
            n = numel(ids);
            radars = table(string(ids(:)), true(n, 1), 2700 * ones(n, 1), repmat({(2840:-1:2800)'}, n, 1), ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(string(edges(:, 1)), string(edges(:, 2)), str2double(edges(:, 3)), ...
                VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
        end
    end

    methods (Test)
        function plantedSolution(testCase)
            % A-B 20, B-C 20, A-C 40 MHz in 2800-2840 MHz: the only plans
            % put A and C on the band edges and B at 2820 MHz.
            P = test_ga_expand_rev1.problem(["A" "B" "C"], ["A" "B" "20"; "B" "C" "20"; "A" "C" "40"]);
            for w = ["links", "sum_delta_f"]
                S = ga_expand_rev1([], P, weight=w, seed=7);
                testCase.verifyEqual(S.status, "solved", w);
                testCase.verifyEqual(S.n_conflicts, 0, w);
                f = S.plan_mhz;
                testCase.verifyEqual(f(2), 2820, w);
                testCase.verifyGreaterThanOrEqual(abs(f(1) - f(3)), 40, w);
                testCase.verifyEqual(S.weight, w);
            end
        end

        function plantedInfeasible(testCase)
            % Three radars 30 MHz apart need 60 MHz; the band is 40 MHz
            % wide. No plan exists: the GA stops with conflicts and says so.
            P = test_ga_expand_rev1.problem(["A" "B" "C"], ["A" "B" "30"; "B" "C" "30"; "A" "C" "30"]);
            for w = ["links", "sum_delta_f"]
                S = ga_expand_rev1([], P, weight=w, seed=7, max_iter=300);
                testCase.verifyEqual(S.status, "not_solved", w);
                testCase.verifyGreaterThan(S.n_conflicts, 0, w);
                testCase.verifyLessThanOrEqual(S.generations, 300 * 4, w);    % at most max_iter per population size
            end
        end

        function nodeAddOrderInducedRows(testCase)
            % Option C (weight_idx_cut_deltaF_node_add_rev5): order by the
            % largest pair separation and, at step k, check only the rows
            % between the first k nodes (expand "induced"). It must solve
            % what the exact search solves, and say so.
            ids = "R" + (1:12);
            e = [ids(1:end-1)', ids(2:end)', repmat("3", 11, 1); ids(1:end-3)', ids(4:end)', repmat("10", 9, 1)];
            P = test_ga_expand_rev1.problem(ids, e);
            S = ga_expand_rev1([], P, weight="pair_delta_f", expand="induced", seed=3);
            testCase.verifyEqual(S.status, "solved");
            testCase.verifyEqual(S.expand, "induced");
            [~, n_conf] = ga_fitness_rev1([], P, S.plan_index);
            testCase.verifyEqual(sum(n_conf, "all"), 0);
            testCase.verifyError(@() ga_expand_rev1([], P, expand="other"), "retune:gaExpand");
        end

        function keepStuckFindsBottleneck(testCase)
            % keep_stuck: when the GA is stuck at its largest population, a
            % radar of the first conflict stays on its current frequency
            % (2700 MHz here) and the search goes on. Three radars each
            % needing 30 MHz in a 40 MHz band: no plan moves all three;
            % keeping one on its current frequency (at least 100 MHz below 2800-2840)
            % leaves two that fit at 2800 and 2840 MHz (40 >= 30). So:
            % solved, one radar kept, one bottleneck whose rows need 30 MHz.
            % Current frequencies 2600, 2650, 2700 MHz (50 MHz apart, so a
            % kept radar clears the others' current frequencies too).
            radars = table(["A"; "B"; "C"], true(3, 1), [2600; 2650; 2700], repmat({(2840:-1:2800)'}, 3, 1), ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(["A"; "B"; "A"], ["B"; "C"; "C"], [30; 30; 30], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            S = ga_expand_rev1([], P, seed=7, keep_stuck=true, max_iter=100);
            testCase.verifyEqual(S.status, "solved");
            testCase.verifyEqual(S.n_conflicts, 0);
            testCase.verifyEqual(numel(S.kept_cols), 1);
            testCase.verifyEqual(S.plan_mhz(S.kept_cols), radars.current_freq_mhz(S.kept_cols));
            testCase.verifyEqual(height(S.bottlenecks), 1);
            testCase.verifyEqual(S.bottlenecks.max_req_mhz(1), 30);
            testCase.verifyEqual(sum(S.first_conflict_count) > 0, true);
        end

        function keepRankChoosesWhoStays(testCase)
            % Two radars that need 30 MHz in a 20 MHz band (2800-2820):
            % one must stay. keep_rank picks it: the lowest rank in the
            % first conflict stays (current frequencies 2600 and 2650 MHz
            % clear the band). Rank A first -> A stays; B first -> B stays.
            radars = table(["A"; "B"], true(2, 1), [2600; 2650], repmat({(2820:-1:2800)'}, 2, 1), ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table("A", "B", 30, VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            S = ga_expand_rev1([], P, seed=1, keep_stuck=true, keep_rank=[1; 2], max_iter=50);
            testCase.verifyEqual(S.status, "solved");
            testCase.verifyEqual(S.kept_cols, 1);
            S = ga_expand_rev1([], P, seed=1, keep_stuck=true, keep_rank=[2; 1], max_iter=50);
            testCase.verifyEqual(S.kept_cols, 2);
        end

        function customWeight(testCase)
            % weight "custom" orders by the given per-node weights.
            P = test_ga_expand_rev1.problem(["A" "B" "C"], ["A" "B" "20"; "B" "C" "20"; "A" "C" "40"]);
            w = zeros(P.n_nodes, 1);
            w(3) = 10;                       % radar C first
            O = ga_order_rev1([], P, weight="custom", node_weight=w);
            testCase.verifyEqual(O.order(1), 3);
            testCase.verifyError(@() ga_order_rev1([], P, weight="custom", node_weight=[1 2]), "retune:gaOrder");
            S = ga_expand_rev1([], P, weight="custom", node_weight=w, seed=7);
            testCase.verifyEqual(S.status, "solved");
        end

        function sameSeedSamePlan(testCase)
            ids = "R" + (1:10);
            e = [ids(1:end-1)', ids(2:end)', repmat("4", 9, 1)];
            P = test_ga_expand_rev1.problem(ids, e);
            S1 = ga_expand_rev1([], P, seed=11);
            S2 = ga_expand_rev1([], P, seed=11);
            testCase.verifyEqual(S1.status, "solved");
            testCase.verifyEqual(S1.plan_mhz, S2.plan_mhz);
            testCase.verifyEqual(S1.seed, 11);
        end

        function solvesWhatExactSolvesBothWeights(testCase)
            % Twelve radars, neighbors 3 MHz apart and every third pair
            % 10 MHz apart: the exact search finds a plan, so both orders
            % must, and the plan clears every edge.
            ids = "R" + (1:12);
            e = [ids(1:end-1)', ids(2:end)', repmat("3", 11, 1); ids(1:end-3)', ids(4:end)', repmat("10", 9, 1)];
            P = test_ga_expand_rev1.problem(ids, e);
            testCase.assumeEqual(solve_exact_rev1([], P).status, "solved");
            for w = ["links", "sum_delta_f"]
                S = ga_expand_rev1([], P, weight=w, seed=3);
                testCase.verifyEqual(S.status, "solved", w);
                [~, n_conf] = ga_fitness_rev1([], P, S.plan_index);
                testCase.verifyEqual(sum(n_conf, "all"), 0, w);
            end
        end

        function nodeStepsExpand(testCase)
            % Default node steps: 1, 2, 3, 4, 6, 8, 12, 16, 24, ... cut
            % below the node count, which is added last. A chain of 12
            % movers: every mover has an edge, so every mover also has a
            % ghost (its current frequency) in the GA rows: 24 nodes ->
            % 1 2 3 4 6 8 12 16 24.
            ids = "R" + (1:12);
            e = [ids(1:end-1)', ids(2:end)', repmat("3", 11, 1)];
            P = test_ga_expand_rev1.problem(ids, e);
            S = ga_expand_rev1([], P, seed=1);
            testCase.verifyEqual(S.n_nodes, 24);
            testCase.verifyEqual(S.node_steps, [1 2 3 4 6 8 12 16 24]);
            testCase.verifyEqual(S.status, "solved");
            % One step only (rev11 behavior) also solves.
            S1 = ga_expand_rev1([], P, seed=1, node_steps=S.n_nodes);
            testCase.verifyEqual(S1.node_steps, S.n_nodes);
            testCase.verifyEqual(S1.status, "solved");
        end
    end
end
