classdef test_ga_conflict_pairs_rev1 < matlab.unittest.TestCase
    %TEST_GA_CONFLICT_PAIRS_REV1 Conflicting pairs of a GA plan, and the
    %   moving radars to keep in place (Nick, December 15, 2026: keep the
    %   radars of the conflicting pairs). Made-up radars: A, B, D move in
    %   2800-2840 MHz; C is fixed at 2820 MHz; D is on 2830 MHz today.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function P = problem()
            band = {(2800:2840)'};
            radars = table(["A"; "B"; "C"; "D"], [true; true; false; true], [2700; 2700; 2820; 2830], ...
                [band; band; {2820}; band], VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(["A"; "A"; "A"], ["B"; "C"; "D"], [20; 10; 10], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
        end

        function idx = index_of(P, f)
            % Candidate index of each frequency f (one per GA column).
            idx = zeros(1, numel(f));
            for k = 1:numel(f)
                idx(k) = find(P.candidates_mhz{k} == f(k));
            end
        end
    end

    methods (Test)
        function clearPlanHasNoPairs(testCase)
            % A 2800, B 2840, D 2815: A-B 40 >= 20; A-C 20 >= 10; A-D 15 >= 10;
            % A to D's ghost (2830) 30 >= 10. No conflict, nothing to keep.
            P = test_ga_conflict_pairs_rev1.problem();
            idx = test_ga_conflict_pairs_rev1.index_of(P, [2800 2840 2815]);
            [C, keep] = ga_conflict_pairs_rev1([], P, idx);
            testCase.verifyEqual(height(C), 0);
            testCase.verifyEqual(keep, strings(0, 1));
        end

        function moverPairKeepsBoth(testCase)
            % A 2805, B 2815: |2805 - 2815| = 10 < 20, a conflict between two
            % movers. A-C 15 >= 10; D 2840: A-D 35 >= 10; A to D's ghost
            % 2830: 25 >= 10. One row; keep A and B.
            P = test_ga_conflict_pairs_rev1.problem();
            idx = test_ga_conflict_pairs_rev1.index_of(P, [2805 2815 2840]);
            [C, keep] = ga_conflict_pairs_rev1([], P, idx);
            testCase.verifyEqual(height(C), 1);
            testCase.verifyEqual(sort([C.radar_a C.radar_b]), ["A" "B"]);
            testCase.verifyEqual(C.required_mhz, 20);
            testCase.verifyEqual(C.separation_mhz, 10);
            testCase.verifyEqual(sort([C.f_a_mhz C.f_b_mhz]), [2805 2815]);
            testCase.verifyEqual(keep, ["A"; "B"]);
        end

        function fixedAndGhostEndsAreNotKept(testCase)
            % A 2826, B 2800, D 2810: A-B 26 >= 20; A-C |2826 - 2820| = 6 < 10
            % (fixed end); A-D 16 >= 10; A to D's ghost |2826 - 2830| = 4 < 10
            % (ghost end). Two rows; only A moves at a conflicting end, so
            % keep A alone: keeping C or D can't clear these conflicts.
            P = test_ga_conflict_pairs_rev1.problem();
            idx = test_ga_conflict_pairs_rev1.index_of(P, [2826 2800 2810]);
            [C, keep] = ga_conflict_pairs_rev1([], P, idx);
            testCase.verifyEqual(height(C), 2);
            testCase.verifyEqual(sort(C.separation_mhz), [4; 6]);
            testCase.verifyEqual(sort([C.kind_a; C.kind_b]), sort(["radar"; "radar"; "radar"; "ghost"]));
            testCase.verifyEqual(keep, "A");
        end

        function exactlyRequiredIsNotAConflict(testCase)
            % A 2800, B 2820: |2800 - 2820| = 20, exactly A-B's 20 MHz, so it
            % clears (red team RT-02: a < to <= change went unseen). C at
            % 2820 and A at 2800: 20 >= 10. D 2840: A-D 40; ghost 2830: 30.
            P = test_ga_conflict_pairs_rev1.problem();
            idx = test_ga_conflict_pairs_rev1.index_of(P, [2800 2820 2840]);
            [C, keep] = ga_conflict_pairs_rev1([], P, idx);
            testCase.verifyEqual(height(C), 0);
            testCase.verifyEqual(keep, strings(0, 1));
        end

        function countMatchesFitness(testCase)
            % The rows are the edges ga_fitness_rev1 counts as conflicts.
            P = test_ga_conflict_pairs_rev1.problem();
            idx = test_ga_conflict_pairs_rev1.index_of(P, [2826 2815 2810]);
            C = ga_conflict_pairs_rev1([], P, idx);
            [~, n_conf] = ga_fitness_rev1([], P, idx);
            % each conflicting edge adds 1 at every moving end
            ends_moving = sum(ismember([C.node_a C.node_b], P.moving_nodes), 2);
            testCase.verifyEqual(sum(ends_moving), sum(n_conf));
        end
    end
end
