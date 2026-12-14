classdef test_solve_exact_rev1 < matlab.unittest.TestCase
    %TEST_SOLVE_EXACT_REV1 Exact search on a GA problem: solved,
    %   infeasible (with the smallest conflicting set), or stopped at the
    %   search limit. Made-up radars only. Movers' current frequencies sit
    %   at 2700 MHz, far enough below the 2800-2840 MHz candidates that
    %   their ghosts never bind, unless a test says otherwise.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function P = problem(ids, moving, cur, edges)
            % Movers get candidates 2800:2840 MHz; fixed radars keep cur.
            n = numel(ids);
            cand = cell(n, 1);
            for k = 1:n
                if moving(k)
                    cand{k} = (2800:2840)';
                else
                    cand{k} = cur(k);
                end
            end
            radars = table(string(ids(:)), logical(moving(:)), cur(:), cand, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(string(edges(:, 1)), string(edges(:, 2)), str2double(edges(:, 3)), ...
                VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
        end

        function f = freq(P, S, id)
            f = S.plan_mhz(P.radar_ids(P.radar_of_node(P.moving_nodes)) == id);
        end
    end

    methods (Test)
        function plantedSolution(testCase)
            % A-B 20, B-C 20, A-C 40 MHz in 2800-2840 MHz: A and C take the
            % band edges and B must sit at 2820 MHz (the only point 20 MHz
            % from both edges).
            P = test_solve_exact_rev1.problem(["A" "B" "C"], [1 1 1], [2700 2700 2700], ...
                ["A" "B" "20"; "B" "C" "20"; "A" "C" "40"]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "solved");
            a = test_solve_exact_rev1.freq(P, S, "A");
            b = test_solve_exact_rev1.freq(P, S, "B");
            c = test_solve_exact_rev1.freq(P, S, "C");
            testCase.verifyEqual(b, 2820);
            testCase.verifyGreaterThanOrEqual(abs(a - c), 40);
            testCase.verifyGreaterThanOrEqual(abs(a - b), 20);
            testCase.verifyGreaterThanOrEqual(abs(b - c), 20);
            testCase.verifyEmpty(S.core_radar_ids);
        end

        function plantedInfeasible(testCase)
            % Three radars 30 MHz apart need 60 MHz; the band is 40 MHz wide.
            % Any two fit (2800 and 2830), so the smallest conflicting set is
            % all three.
            P = test_solve_exact_rev1.problem(["A" "B" "C"], [1 1 1], [2700 2700 2700], ...
                ["A" "B" "30"; "B" "C" "30"; "A" "C" "30"]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "infeasible");
            testCase.verifyEqual(sort(S.core_radar_ids), ["A"; "B"; "C"]);
        end

        function componentsSolvedSeparately(testCase)
            % {A, B, C} as in plantedInfeasible; {D, E} 10 MHz apart is
            % solvable. Overall infeasible; the core is only A, B, C; D and E
            % still get frequencies.
            P = test_solve_exact_rev1.problem(["A" "B" "C" "D" "E"], [1 1 1 1 1], 2700 * ones(1, 5), ...
                ["A" "B" "30"; "B" "C" "30"; "A" "C" "30"; "D" "E" "10"]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "infeasible");
            testCase.verifyEqual(sort(S.core_radar_ids), ["A"; "B"; "C"]);
            testCase.verifyEqual(height(S.components), 2);
            d = test_solve_exact_rev1.freq(P, S, "D");
            e = test_solve_exact_rev1.freq(P, S, "E");
            testCase.verifyGreaterThanOrEqual(abs(d - e), 10);
        end

        function emptyDomainAlone(testCase)
            % Fixed F at 2820 MHz needs 30 MHz from mover G; every candidate
            % in 2800-2840 MHz is within 20 MHz of 2820. G alone is the core.
            P = test_solve_exact_rev1.problem(["F" "G"], [0 1], [2820 2700], ["F" "G" "30"]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "infeasible");
            testCase.verifyEqual(S.core_radar_ids, "G");
            testCase.verifyEqual(S.domain_size, 0);
        end

        function currentFrequencyOfOtherMover(testCase)
            % Any order: mover H's current frequency (2830 MHz) stays a
            % constraint on mover I (25 MHz). I's candidates within 25 MHz
            % of 2830 (2806-2840) drop out, leaving 2800-2805: 6 values.
            % H must also clear I's current 2700 MHz, which it does.
            P = test_solve_exact_rev1.problem(["H" "I"], [1 1], [2830 2700], ["H" "I" "25"]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "solved");
            cols = P.radar_ids(P.radar_of_node(P.moving_nodes));
            testCase.verifyEqual(S.domain_size(cols == "I"), 6);
            testCase.verifyLessThanOrEqual(test_solve_exact_rev1.freq(P, S, "I"), 2805);
        end

        function searchLimit(testCase)
            % One search node is too few for the three-radar problem.
            P = test_solve_exact_rev1.problem(["A" "B" "C"], [1 1 1], [2700 2700 2700], ...
                ["A" "B" "20"; "B" "C" "20"; "A" "C" "40"]);
            S = solve_exact_rev1([], P, max_nodes=1);
            testCase.verifyEqual(S.status, "limit");
        end
    end
end
