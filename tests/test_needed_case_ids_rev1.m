classdef test_needed_case_ids_rev1 < matlab.unittest.TestCase
    %TEST_NEEDED_CASE_IDS_REV1 Which link budget cases a run computes
    %   (Nick, December 17, 2026, 23:07: run the cases only when asked).
    %   Made-up case ids.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    properties
        ids = ["base"; "in_m6"; "rel1"; "in_m10"]
    end

    methods (Test)
        function neededIsWhatScenariosAndMarginName(testCase)
            % Scenarios name rel1 twice and a blank (the baseline); the
            % margin names in_m10. By hand: rel1, in_m10, in sheet order.
            got = needed_case_ids_rev1([], "needed", testCase.ids, ["" "rel1" "rel1"], "in_m10");
            testCase.verifyEqual(got, ["rel1"; "in_m10"]);
        end

        function neededMayBeEmpty(testCase)
            % Only the baseline scenario and no margin: no case to run.
            got = needed_case_ids_rev1([], "needed", testCase.ids, "", "");
            testCase.verifyEqual(got, strings(0, 1));
        end

        function allAndNone(testCase)
            testCase.verifyEqual(needed_case_ids_rev1([], "all", testCase.ids, "", ""), testCase.ids);
            testCase.verifyEqual(needed_case_ids_rev1([], "none", testCase.ids, "", ""), strings(0, 1));
        end

        function noneStopsWhenSomethingNeedsACase(testCase)
            % none with a scenario or the margin naming a case is a
            % contradiction: stop rather than run without it.
            testCase.verifyError(@() needed_case_ids_rev1([], "none", testCase.ids, "rel1", ""), "retune:linkBudgetCases");
            testCase.verifyError(@() needed_case_ids_rev1([], "none", testCase.ids, "", "in_m10"), "retune:linkBudgetCases");
        end

        function unknownCaseStops(testCase)
            % A scenario naming a case the sheet doesn't have.
            testCase.verifyError(@() needed_case_ids_rev1([], "needed", testCase.ids, "rel7", ""), "retune:linkBudgetCases");
        end
    end
end
