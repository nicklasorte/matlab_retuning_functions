classdef test_ga_solve_rev1 < matlab.unittest.TestCase
    %TEST_GA_SOLVE_REV1 GA fallback on the same problem struct the exact
    %   search uses (Nick, December 14, 2026: exact search first, GA for a
    %   group too big for it). Planted-solution and planted-infeasible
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
            radars = table(string(ids(:)), true(n, 1), 2700 * ones(n, 1), repmat({(2800:2840)'}, n, 1), ...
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
            P = test_ga_solve_rev1.problem(["A" "B" "C"], ["A" "B" "20"; "B" "C" "20"; "A" "C" "40"]);
            S = ga_solve_rev1([], P, seed=7);
            testCase.verifyEqual(S.status, "solved");
            testCase.verifyEqual(S.n_conflicts, 0);
            f = S.plan_mhz;
            testCase.verifyEqual(f(2), 2820);
            testCase.verifyGreaterThanOrEqual(abs(f(1) - f(3)), 40);
        end

        function plantedInfeasible(testCase)
            % Three radars 30 MHz apart need 60 MHz; the band is 40 MHz wide.
            % No plan exists, so the GA stops with conflicts left and says so.
            P = test_ga_solve_rev1.problem(["A" "B" "C"], ["A" "B" "30"; "B" "C" "30"; "A" "C" "30"]);
            S = ga_solve_rev1([], P, seed=7, max_generations=300);
            testCase.verifyEqual(S.status, "not_solved");
            testCase.verifyGreaterThan(S.n_conflicts, 0);
            testCase.verifyLessThanOrEqual(S.generations, 300);
        end

        function sameSeedSamePlan(testCase)
            % Ten radars 4 MHz apart in a chain: same seed, same plan.
            ids = "R" + (1:10);
            e = [ids(1:end-1)', ids(2:end)', repmat("4", 9, 1)];
            P = test_ga_solve_rev1.problem(ids, e);
            S1 = ga_solve_rev1([], P, seed=11);
            S2 = ga_solve_rev1([], P, seed=11);
            testCase.verifyEqual(S1.status, "solved");
            testCase.verifyEqual(S1.plan_mhz, S2.plan_mhz);
            testCase.verifyEqual(S1.seed, 11);
        end

        function solvesWhatExactSolves(testCase)
            % Twelve radars, each pair of neighbors 3 MHz apart and every
            % third pair 10 MHz apart: the exact search finds a plan, and so
            % must the GA; the GA's plan clears every edge.
            ids = "R" + (1:12);
            e = [ids(1:end-1)', ids(2:end)', repmat("3", 11, 1); ids(1:end-3)', ids(4:end)', repmat("10", 9, 1)];
            P = test_ga_solve_rev1.problem(ids, e);
            testCase.assumeEqual(solve_exact_rev1([], P).status, "solved");
            S = ga_solve_rev1([], P, seed=3);
            testCase.verifyEqual(S.status, "solved");
            [~, n_conf] = ga_fitness_rev1([], P, S.plan_index);
            testCase.verifyEqual(sum(n_conf, "all"), 0);
        end
    end
end
