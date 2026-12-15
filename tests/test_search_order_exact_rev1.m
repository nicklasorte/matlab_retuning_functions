classdef test_search_order_exact_rev1 < matlab.unittest.TestCase
    %TEST_SEARCH_ORDER_EXACT_REV1 The exact search takes candidates in list
    %   order, so a high-first list starts at the top of the band and works
    %   down (Nick, December 15, 2026: ATC from 2900 MHz down). Made-up
    %   radars; expected channels worked out by hand.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function P = problem(band)
            % A and B move into the band and need 10 MHz between them; C is
            % fixed at 2700 MHz, far away. Today both are at 2750 MHz.
            radars = table(["A"; "B"; "C"], [true; true; false], [2750; 2760; 2700], {band; band; 2700}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(["A"; "A"], ["B"; "C"], [10; 1], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
        end
    end

    methods (Test)
        function highFirstTakesTheTop(testCase)
            % 2900 down to 2800: the first mover takes 2900, the other the
            % highest channel 10 MHz away, 2890.
            S = solve_exact_rev1([], test_search_order_exact_rev1.problem((2900:-1:2800)'));
            testCase.verifyEqual(S.status, "solved");
            testCase.verifyEqual(sort(S.plan_mhz, "descend"), [2900; 2890]);
        end

        function lowFirstTakesTheBottom(testCase)
            S = solve_exact_rev1([], test_search_order_exact_rev1.problem((2800:1:2900)'));
            testCase.verifyEqual(S.status, "solved");
            testCase.verifyEqual(sort(S.plan_mhz), [2800; 2810]);
        end
    end
end
