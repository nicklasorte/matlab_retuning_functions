classdef test_scenario_status_rev1 < matlab.unittest.TestCase
    %TEST_SCENARIO_STATUS_REV1 A stopped scenario: a result or a failure.
    %   By hand: no plan (INFEASIBLE) and implied infeasibility are results;
    %   no plan in the time limit (UNKNOWN) is a result; anything else
    %   (a check that fails, a bad input) is a failure.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function classifies(testCase)
            e = MException("retune:cpsat", "CP-SAT run failed: no plan: INFEASIBLE");
            [s, f] = scenario_status_rev1(e, "S0");
            testCase.verifyEqual([s, string(f)], ["infeasible", "false"]);
            e = MException("retune:cpsatImpliedInfeasible", "Nested in x, whose problem has no plan.");
            [s, f] = scenario_status_rev1(e, "S0");
            testCase.verifyEqual([s, string(f)], ["infeasible (implied by S0)", "false"]);
            e = MException("retune:cpsat", "CP-SAT run failed: no plan: UNKNOWN");
            [s, f] = scenario_status_rev1(e, "S0");
            testCase.verifyEqual([s, string(f)], ["no plan in the time limit", "false"]);
            e = MException("retune:cpsatStep3", "The check finds 3 failing rows.");
            [s, f] = scenario_status_rev1(e, "S0");
            testCase.verifyTrue(startsWith(s, "error: retune:cpsatStep3"));
            testCase.verifyTrue(f);
            e = MException("retune:cpsat", "CP-SAT run failed: a bound from the looser problem contradicts this problem");
            [~, f] = scenario_status_rev1(e, "S0");
            testCase.verifyTrue(f);
        end
    end
end
