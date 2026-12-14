classdef test_build_staged_problem_rev1 < matlab.unittest.TestCase
    %TEST_BUILD_STAGED_PROBLEM_REV1 Two steps solved together (Nick,
    %   December 14, 2026): step 1 finishes before step 2 starts, so a
    %   step-1 radar's old frequency no longer constrains step-2 radars.
    %   Its new channel still clears everyone's current and new
    %   frequencies. Made-up laydown, MHz:
    %     S  step 2, current 2710, candidates 2800:2840
    %     B  step 1, current 2850, candidates 2900:2950
    %   S needs 60 MHz from B.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function [R, E, step] = laydown()
            R = table(["S"; "B"], [true; true], [2710; 2850], {(2800:2840)'; (2900:2950)'}, [1; 2], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            E = table("S", "B", 60, VariableNames=["tx", "rx", "required_mhz"]);
            step = [2; 1];
        end
    end

    methods (Test)
        function sameStepHasNoPlan(testCase)
            % One step: S must clear B's current 2850 by 60 (c <= 2790):
            % no candidate. Built without steps, no plan.
            [R, E] = test_build_staged_problem_rev1.laydown();
            S = solve_exact_rev1([], build_ga_problem_rev1([], R, E));
            testCase.verifyEqual(S.status, "infeasible");
        end

        function twoStepsHavePlan(testCase)
            % B moves first: 2850 is gone. B at 2900 or above is >= 60 MHz
            % from every S candidate (2840 + 60 = 2900): solved.
            [R, E, step] = test_build_staged_problem_rev1.laydown();
            P = build_staged_problem_rev1([], R, E, step);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "solved");
            f = S.plan_mhz;
            testCase.verifyGreaterThanOrEqual(abs(f(1) - f(2)), 60);
        end

        function laterMoverCurrentStillCounts(testCase)
            % Add T (step 2, current 2920, candidates 2800:2840) needing 40
            % from B. During step 1, T is still at 2920, so B must clear it:
            % every B candidate in 2900:2950 is within 40 of 2920 (2880 to
            % 2960 is ruled out): no plan.
            [R, E, step] = test_build_staged_problem_rev1.laydown();
            R = [R; table("T", true, 2920, {(2800:2840)'}, 3, VariableNames=R.Properties.VariableNames)];
            E = [E; table("T", "B", 40, VariableNames=E.Properties.VariableNames)];
            P = build_staged_problem_rev1([], R, E, [step; 2]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "infeasible");
        end

        function sameStepRadarsStillAnyOrder(testCase)
            % Two step-1 radars keep the any-order rule between them: B2
            % (step 1, current 2905, candidates 2900:2950) needs 50 from B.
            % B can't use 2900:2950 within 50 of B2's current 2905 (2855 to
            % 2955 ruled out): no plan for B.
            [R, E, step] = test_build_staged_problem_rev1.laydown();
            R = [R; table("B2", true, 2905, {(2900:2950)'}, 4, VariableNames=R.Properties.VariableNames)];
            E = [E; table("B2", "B", 50, VariableNames=E.Properties.VariableNames)];
            P = build_staged_problem_rev1([], R, E, [step; 1]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "infeasible");
        end

        function stepTwoRadarsStillAnyOrder(testCase)
            % Red team RT-05: two step-2 radars keep the any-order rule
            % between them. S2 (step 2, current 2815, candidates 2800:2840)
            % needs 30 MHz from S: S's candidates within 30 of S2's current
            % 2815 (2786 to 2844) are ruled out, which is all of 2800:2840:
            % no plan.
            [R, E, step] = test_build_staged_problem_rev1.laydown();
            R = [R; table("S2", true, 2815, {(2800:2840)'}, 5, VariableNames=R.Properties.VariableNames)];
            E = [E; table("S2", "S", 30, VariableNames=E.Properties.VariableNames)];
            P = build_staged_problem_rev1([], R, E, [step; 2]);
            S = solve_exact_rev1([], P);
            testCase.verifyEqual(S.status, "infeasible");
        end

        function stepChecks(testCase)
            % A fixed radar must have step 0; a mover needs step 1 or 2.
            [R, E] = test_build_staged_problem_rev1.laydown();
            testCase.verifyError(@() build_staged_problem_rev1([], R, E, [2; 0]), "retune:stagedProblem");
            testCase.verifyError(@() build_staged_problem_rev1([], R, E, [2; 1; 1]), "retune:stagedProblem");
        end
    end
end
