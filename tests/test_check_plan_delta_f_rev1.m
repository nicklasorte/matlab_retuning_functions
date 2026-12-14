classdef test_check_plan_delta_f_rev1 < matlab.unittest.TestCase
    %TEST_CHECK_PLAN_DELTA_F_REV1 Final check of a frequency plan against
    %   every directed required separation (delta F) from the link budget,
    %   with the any-order rule. Expected values worked out by hand.
    %
    %   Laydown: radars 1 and 2 move (current 2750 and 2760 MHz); radars 3
    %   and 4 are fixed at 2850 and 2855 MHz. Directed rows: 1->2 20,
    %   2->1 30, 1->3 40, 3->2 15, 3->4 10 MHz.

    properties
        radars
        edges
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            testCase.radars = table((1:4)', [true; true; false; false], [2750; 2760; 2850; 2855], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz"]);
            testCase.edges = table([1; 2; 1; 3; 3], [2; 1; 3; 2; 4], [20; 30; 40; 15; 10], ...
                VariableNames=["tx", "rx", "required_mhz"]);
        end
    end

    methods (Test)
        function clearPlan(testCase)
            % New: 1 = 2900, 2 = 2800 MHz.
            % 1->2: new-new 100, new tx vs current rx |2900-2760| 140,
            %       current tx vs new rx |2750-2800| 50 -> min 50, margin 30
            % 2->1: 100, |2800-2750| 50, |2760-2900| 140 -> 50, margin 20
            % 1->3: |2900-2850| 50, rx fixed (n/a), |2750-2850| 100 -> 50,
            %       margin 10
            % 3->2: 50, |2850-2760| 90, tx fixed (n/a) -> 50, margin 35
            % 3->4: fixed only, |2850-2855| 5 < 10 -> today's conflict,
            %       margin -5, not counted against the plan
            s = check_plan_delta_f_rev1([], testCase.radars, testCase.edges, [2900; 2800; 2850; 2855]);
            T = s.rows;
            testCase.verifyEqual(T.min_sep_mhz, [50; 50; 50; 50; 5]);
            testCase.verifyEqual(T.margin_mhz, [30; 20; 10; 35; -5]);
            testCase.verifyEqual(T.pass, [true; true; true; true; false]);
            testCase.verifyEqual(T.fixed_only, [false; false; false; false; true]);
            % RT-01: current-frequency terms only when both ends move;
            % rows 3 and 4 have a fixed end, so both terms are NaN there.
            testCase.verifyEqual(T{3:4, ["sep_tx_new_rx_cur_mhz", "sep_tx_cur_rx_new_mhz"]}, NaN(2, 2));
            testCase.verifyEqual(s.n_rows, 5);
            testCase.verifyEqual(s.n_checked, 4);
            testCase.verifyEqual(s.n_fail, 0);
            testCase.verifyEqual(s.n_fixed_only_fail, 1);
            testCase.verifyTrue(s.all_pass);
            testCase.verifyEqual(s.min_margin_mhz, 10);
        end

        function anyOrderFailure(testCase)
            % New: 1 = 2900, 2 = 2770 MHz.
            % 1->2: new-new 130, |2900-2760| 140, |2750-2770| 20 -> 20 =
            %       required 20: passes (exactly equal is clear), margin 0
            % 2->1: 130, new tx 2770 vs current rx 2750 = 20 < 30 -> fails,
            %       margin -10
            s = check_plan_delta_f_rev1([], testCase.radars, testCase.edges, [2900; 2770; 2850; 2855]);
            testCase.verifyEqual(s.rows.margin_mhz(1:2), [0; -10]);
            testCase.verifyEqual(s.rows.pass(1:2), [true; false]);
            testCase.verifyEqual(s.n_fail, 1);
            testCase.verifyFalse(s.all_pass);
            testCase.verifyEqual(s.min_margin_mhz, -10);
        end

        function perRadarSummary(testCase)
            % Plan from anyOrderFailure: radar 1 is in rows 1-3 (min margin
            % -10, row 2 fails), radar 2 in rows 1, 2, 4 (min -10), radar 3
            % in rows 3, 4 and the fixed-only row 5 (plan rows only: min 10),
            % radar 4 only in the fixed-only row (no plan rows: NaN).
            s = check_plan_delta_f_rev1([], testCase.radars, testCase.edges, [2900; 2770; 2850; 2855]);
            R = s.radars;
            testCase.verifyEqual(R.n_rows, [3; 3; 2; 0]);
            testCase.verifyEqual(R.min_margin_mhz, [-10; -10; 10; NaN]);
            testCase.verifyEqual(R.pass, [false; false; true; true]);
        end

        function sameRadarRecordsNewToNewOnly(testCase)
            % Records 1 and 2 of one radar (radar_group 10), current 2750
            % and 2760 MHz, pair offset 1->2 15 MHz. New: 2770 and 2790.
            % They switch together, so only new-new counts: |2770-2790| =
            % 20 >= 15, margin 5, pass; the any-order columns are NaN.
            % Without radar_group the row also checks new 2770 against
            % current 2760: 10 < 15, margin -5, fail.
            r = table([1; 2], [true; true], [2750; 2760], [10; 10], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "radar_group"]);
            e = table(1, 2, 15, VariableNames=["tx", "rx", "required_mhz"]);
            s = check_plan_delta_f_rev1([], r, e, [2770; 2790]);
            testCase.verifyEqual(s.rows.margin_mhz, 5);
            testCase.verifyTrue(s.rows.same_radar);
            testCase.verifyEqual([s.rows.sep_tx_new_rx_cur_mhz, s.rows.sep_tx_cur_rx_new_mhz], [NaN NaN]);
            testCase.verifyTrue(s.all_pass);
            s0 = check_plan_delta_f_rev1([], removevars(r, "radar_group"), e, [2770; 2790]);
            testCase.verifyEqual(s0.rows.margin_mhz, -5);
            testCase.verifyFalse(s0.all_pass);
        end

        function todaysGapNotCountedAgainstPlan(testCase)
            % RT-01. Radar 1 moves from 2795 to 2900 MHz; radar 2 is fixed
            % at 2800 MHz; 10 MHz each way. New against new: |2900-2800| =
            % 100, margin 90, pass. Today's gap |2795-2800| = 5 < 10 can't
            % be changed by any plan: reported as pre_existing, not
            % counted. Expected all_pass true, n_fail 0, n_pre_existing 2.
            r = table([1; 2], [true; false], [2795; 2800], VariableNames=["radar_id", "moving", "current_freq_mhz"]);
            e = table([1; 2], [2; 1], [10; 10], VariableNames=["tx", "rx", "required_mhz"]);
            s = check_plan_delta_f_rev1([], r, e, [2900; 2800]);
            testCase.verifyTrue(s.all_pass);
            testCase.verifyEqual(s.n_fail, 0);
            testCase.verifyEqual(s.rows.margin_mhz, [90; 90]);
            testCase.verifyEqual(s.rows.today_sep_mhz, [5; 5]);
            testCase.verifyEqual(s.rows.pre_existing, [true; true]);
            testCase.verifyEqual(s.n_pre_existing, 2);
        end

        function nonFiniteInputsError(testCase)
            % RT-03: a NaN new frequency must not pass. RT-05: a NaN or
            % negative required separation is an input error.
            testCase.verifyError(@() check_plan_delta_f_rev1([], testCase.radars, testCase.edges, ...
                [NaN; 2800; 2850; 2855]), "retune:planCheck");
            e = testCase.edges;
            e.required_mhz(2) = NaN;
            testCase.verifyError(@() check_plan_delta_f_rev1([], testCase.radars, e, [2900; 2800; 2850; 2855]), ...
                "retune:planCheck");
            e.required_mhz(2) = -1;
            testCase.verifyError(@() check_plan_delta_f_rev1([], testCase.radars, e, [2900; 2800; 2850; 2855]), ...
                "retune:planCheck");
        end

        function duplicateRadarIdErrors(testCase)
            % RT-10: records [1; 1; 2] would be matched to the first record
            % only, so the second record's separations would go unchecked.
            r = table([1; 1; 2], [true; true; false], [2750; 2760; 2850], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz"]);
            e = table([1; 2], [2; 1], [20; 20], VariableNames=["tx", "rx", "required_mhz"]);
            testCase.verifyError(@() check_plan_delta_f_rev1([], r, e, [2800; 2850; 2850]), "retune:planCheck");
        end

        function singleFixedOnlyRow(testCase)
            % RT-11: one row between two fixed radars (2800 and 2805 MHz,
            % needs 10): today's shortfall is reported, nothing is checked
            % against the plan. n_checked 0, n_fixed_only_fail 1,
            % all_pass true (no plan rows), min_margin_mhz NaN, and both
            % radars have n_rows 0.
            r = table([1; 2], [false; false], [2800; 2805], VariableNames=["radar_id", "moving", "current_freq_mhz"]);
            e = table(1, 2, 10, VariableNames=["tx", "rx", "required_mhz"]);
            s = check_plan_delta_f_rev1([], r, e, [2800; 2805]);
            testCase.verifyEqual(s.n_checked, 0);
            testCase.verifyEqual(s.n_fixed_only_fail, 1);
            testCase.verifyTrue(s.all_pass);
            testCase.verifyEqual(s.min_margin_mhz, NaN);
            testCase.verifyEqual(s.radars.n_rows, [0; 0]);
        end

        function fixedRadarMustNotMove(testCase)
            testCase.verifyError(@() check_plan_delta_f_rev1([], testCase.radars, testCase.edges, ...
                [2900; 2800; 2851; 2855]), "retune:planCheck");
        end

        function badInputs(testCase)
            testCase.verifyError(@() check_plan_delta_f_rev1([], testCase.radars, testCase.edges, [2900; 2800]), ...
                "retune:planCheck");
            e = testCase.edges;
            e.rx(1) = 9;
            testCase.verifyError(@() check_plan_delta_f_rev1([], testCase.radars, e, [2900; 2800; 2850; 2855]), ...
                "retune:planCheck");
        end
    end
end
