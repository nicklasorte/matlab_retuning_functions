classdef test_exempt_staged_rev1 < matlab.unittest.TestCase
    %TEST_EXEMPT_STAGED_REV1 exempt_infeasible_movers_rev1 with steps: a
    %   step-1 mover's old frequency no longer blocks a step-2 mover
    %   (build_staged_problem_rev1), so the step-2 mover isn't exempt.
    %   Made-up radars:
    %     N  step 1, today 2850 MHz, candidates 3000:-10:2950
    %     A  step 2, today 2750 MHz, candidates 2900:-10:2800
    %     row N-A needs 60 MHz.
    %   Without steps, A must clear N's old 2850 MHz by 60 MHz: every
    %   candidate in 2800-2900 is within 50 MHz of 2850, so A has none and
    %   is exempt. With steps (N first), N's old frequency is gone before A
    %   moves: A keeps all 11 candidates and nothing is exempt.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Test)
        function stagedGhostDoesNotBlock(testCase)
            radars = table(["N"; "A"], [true; true], [2850; 2750], {(3000:-10:2950)'; (2900:-10:2800)'}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            edges = table("N", "A", 60, VariableNames=["tx", "rx", "required_mhz"]);
            [~, ex] = exempt_infeasible_movers_rev1([], radars, edges);
            testCase.verifyEqual(string(ex.radar_id), "A");
            [r2, ex2] = exempt_infeasible_movers_rev1([], radars, edges, step=[1; 2]);
            testCase.verifyEmpty(ex2);
            testCase.verifyTrue(all(r2.moving));
        end

        function stepLengthChecked(testCase)
            radars = table(["N"; "A"], [true; true], [2850; 2750], {(3000:-10:2950)'; (2900:-10:2800)'}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            edges = table("N", "A", 60, VariableNames=["tx", "rx", "required_mhz"]);
            testCase.verifyError(@() exempt_infeasible_movers_rev1([], radars, edges, step=1), "retune:gaExempt");
        end
    end
end
