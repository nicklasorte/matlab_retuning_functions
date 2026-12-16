classdef test_check_plan_switch_order_rev1 < matlab.unittest.TestCase
    %TEST_CHECK_PLAN_SWITCH_ORDER_REV1 Final check of a frequency plan with
    %   a switch order (switch_seq): at each switch, a radar's new
    %   frequency must clear the current frequency of every radar that
    %   switches later and the new frequency of every radar that already
    %   switched; at the end every pair clears new to new. Equal switch_seq
    %   values on two radars mean either order (both new-to-current gaps
    %   bind). Expected values worked out by hand.
    %
    %   Laydown: radars 1 and 2 move (current 100 and 120 MHz, new 120 and
    %   140 MHz); radar 3 is fixed at 200 MHz. Rows: 1->2 20, 2->1 20,
    %   2->3 50 MHz.

    properties
        radars
        edges
        new_f
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            testCase.radars = table((1:3)', [true; true; false], [100; 120; 200], [2; 1; NaN], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "switch_seq"]);
            testCase.edges = table([1; 2; 2], [2; 1; 3], [20; 20; 50], VariableNames=["tx", "rx", "required_mhz"]);
            testCase.new_f = [120; 140; 200];
        end
    end

    methods (Test)
        function rightOrderPasses(testCase)
            % Radar 2 switches first (120 -> 140): radar 1 still at 100,
            % |140 - 100| = 40 >= 20. Radar 1 switches second (100 -> 120):
            % radar 2 already at 140, |120 - 140| = 20 >= 20. New to new
            % 20 >= 20. 2->3: radar 3 fixed, |140 - 200| = 60 >= 50.
            % All pass; smallest margin 0 MHz (1->2 and 2->1 new to new).
            s = check_plan_switch_order_rev1([], testCase.radars, testCase.edges, testCase.new_f);
            testCase.verifyTrue(s.all_pass);
            testCase.verifyEqual(s.n_fail, 0);
            testCase.verifyEqual(s.min_margin_mhz, 0);
            % 1->2: tx (radar 1) switches after rx: binding gap is
            % |current tx - new rx| = |100 - 140| = 40 (rx switched first,
            % so tx's current must clear rx's new); tx new vs rx current
            % doesn't bind.
            testCase.verifyEqual(s.rows.sep_order_mhz(1), 40);
            testCase.verifyEqual(s.rows.order(1), "rx_first");
        end

        function wrongOrderFails(testCase)
            % Radar 1 first (100 -> 120) while radar 2 still at 120:
            % |120 - 120| = 0 < 20, so rows 1->2 and 2->1 fail (2 rows).
            r = testCase.radars; r.switch_seq = [1; 2; NaN];
            s = check_plan_switch_order_rev1([], r, testCase.edges, testCase.new_f);
            testCase.verifyFalse(s.all_pass);
            testCase.verifyEqual(s.n_fail, 2);
            testCase.verifyEqual(s.min_margin_mhz, -20);
        end

        function tieMeansEitherOrder(testCase)
            % Same switch_seq: both new-to-current gaps bind, so the
            % 1-before-2 conflict (0 MHz) fails as in wrongOrderFails.
            r = testCase.radars; r.switch_seq = [1; 1; NaN];
            s = check_plan_switch_order_rev1([], r, testCase.edges, testCase.new_f);
            testCase.verifyEqual(s.n_fail, 2);
            testCase.verifyEqual(s.rows.order(1), "either");
        end

        function tiesMatchAnyOrderCheck(testCase)
            % With every mover on one switch_seq the rule is the any-order
            % rule, so the result matches check_plan_delta_f_rev1 row by row.
            r = table((1:5)', [true; true; true; false; false], [2750; 2760; 2770; 2850; 2855], ones(5, 1), ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "switch_seq"]);
            e = table([1; 2; 1; 3; 4; 3; 2], [2; 1; 3; 1; 2; 5; 5], [20; 30; 40; 15; 10; 60; 35], ...
                VariableNames=["tx", "rx", "required_mhz"]);
            f = [2890; 2810; 2860; 2850; 2855];
            a = check_plan_delta_f_rev1([], r(:, 1:3), e, f);
            b = check_plan_switch_order_rev1([], r, e, f);
            testCase.verifyEqual(b.rows.pass, a.rows.pass);
            testCase.verifyEqual(b.rows.margin_mhz, a.rows.margin_mhz);
            testCase.verifyEqual(b.n_fail, a.n_fail);
        end

        function sameRadarNewToNewOnly(testCase)
            % Records 1 and 2 are one radar (group "g"), switching together:
            % only new to new counts, |120 - 140| = 20 >= 20, pass.
            r = testCase.radars; r.radar_group = ["g"; "g"; "h"]; r.switch_seq = [1; 1; NaN];
            s = check_plan_switch_order_rev1([], r, testCase.edges, testCase.new_f);
            testCase.verifyTrue(s.all_pass);
            testCase.verifyTrue(all(s.rows.same_radar(1:2)));
        end

        function fixedEndNewToNewOnly(testCase)
            % Radar 2 new at 160 MHz: |160 - 200| = 40 < 50, fails 2->3 by
            % -10 MHz. Today's 2->3 gap |120 - 200| = 80 isn't a plan check.
            f = testCase.new_f; f(2) = 160;
            s = check_plan_switch_order_rev1([], testCase.radars, testCase.edges, f);
            testCase.verifyFalse(s.rows.pass(3));
            testCase.verifyEqual(s.rows.margin_mhz(3), -10);
        end

        function badInputsFail(testCase)
            r = testCase.radars; r.switch_seq(1) = NaN;               % mover with no switch_seq
            testCase.verifyError(@() check_plan_switch_order_rev1([], r, testCase.edges, testCase.new_f), "retune:planCheck");
            r = testCase.radars; r.radar_group = ["g"; "g"; "h"];       % one radar, two switch_seq values
            testCase.verifyError(@() check_plan_switch_order_rev1([], r, testCase.edges, testCase.new_f), "retune:planCheck");
            f = testCase.new_f; f(3) = 210;                             % fixed radar moved
            testCase.verifyError(@() check_plan_switch_order_rev1([], testCase.radars, testCase.edges, f), "retune:planCheck");
            r = testCase.radars; r.switch_seq = [];                     % no switch_seq column
            testCase.verifyError(@() check_plan_switch_order_rev1([], r, testCase.edges, testCase.new_f), "retune:planCheck");
        end
    end
end
