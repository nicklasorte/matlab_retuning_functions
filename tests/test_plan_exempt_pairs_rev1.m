classdef test_plan_exempt_pairs_rev1 < matlab.unittest.TestCase
% Made-up radars. A and B stay at 2800 and 2825 MHz; C moves from 2700 to
% 2900 MHz; D stays at 2805 MHz.
    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Test)
        function countsPairsNotRows(testCase)
            % By hand: A-B needs 74 both ways and has 25 (49 short, one
            % pair); A-D needs 5 and has 5 (met); B-D needs 21 and has 20
            % (1 short); A-C has a mover, so the check itself covers it.
            R = table(["A"; "B"; "C"; "D"], [false; false; true; false], [2800; 2825; 2700; 2805], [NaN; NaN; 1; NaN], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "switch_seq"]);
            E = table(["A"; "B"; "A"; "D"; "A"], ["B"; "A"; "D"; "B"; "C"], [74; 74; 5; 21; 30], VariableNames=["tx", "rx", "required_mhz"]);
            C = check_plan_switch_order_rev1([], R, E, [2800; 2825; 2900; 2805]);
            testCase.verifyEqual(C.n_fail, 0);
            s = plan_exempt_pairs_rev1([], C.rows);
            testCase.verifyEqual([s.n, s.worst_mhz], [2, 49]);
            testCase.verifySubstring(s.text, "separation given: 2, by up to 49 MHz");
            s = plan_exempt_pairs_rev1([], C.rows(3, :));    % A-D only: met
            testCase.verifyEqual([s.n, s.worst_mhz], [0, 0]);
            testCase.verifyTrue(endsWith(s.text, "separation given: 0"));
            testCase.verifyEqual(plan_exempt_pairs_rev1([], C.rows([], :)).n, 0);
        end
    end
end
