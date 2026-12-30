classdef test_plan_interference_rev1 < matlab.unittest.TestCase
    %TEST_PLAN_INTERFERENCE_REV1 I/N of a finished plan against the criterion and today.
    %   Made-up radars. FDR is 2 dB per MHz from 0 to 50 MHz (100 dB at the
    %   end, held past it); criterion +10 dB. Frequencies (MHz):
    %     A1 2710 -> 2850, A2 2750 released (radar A; 2865 in the plan, 5 MHz
    %     from N1, so counting a released record would show); N1 2720 -> 2870;
    %     B1 2780 -> 2900; C1 2800 and E1 2805 stay.
    %   I/N before FDR, then by hand, plan and today:
    %     A1>N1 60: plan 20 MHz, 60-40 = 20 (10 above). Today A1 10 MHz: 40,
    %               A2 30 MHz: 0; worst 40. Better by 20.
    %     N1>A1 45: plan 5: below. Today 25 (A1), above.
    %     A1>B1 115: plan 50 MHz: 15 (5 above). Today A2 30 MHz: 55. Better.
    %     B1>N1 80: plan 30 MHz: 20 (10 above). Today 60 MHz, FDR 120 given:
    %               -40. Worse.
    %     N1>B1 70: plan 30 MHz: exactly 10: at the criterion passes.
    %     C1>E1 30: 5 MHz both: 20 (10 above). Same.
    %     B1>A1: no I/N (outside the screen): not checked.

    properties
        plan
        gmf
        ev
        curves
        edges
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function inputs(testCase)
            id = ["A1"; "A2"; "N1"; "B1"; "C1"; "E1"];
            testCase.gmf = table(id, [1; 1; 2; 3; 4; 5], ["ASR"; "ASR"; "WX"; "ASR"; "ASR"; "ASR"], ["LA"; "LA"; "LN"; "LB"; "LC"; "LE"], ...
                ["ATC"; "ATC"; "NEXRAD"; "ATC"; "ATC"; "ATC"], [2710; 2750; 2720; 2780; 2800; 2805], [40; 40; 40; 41; 42; 42], [-100; -100; -99; -100; -100; -99], ...
                VariableNames=["gmf_serial", "site_id", "radar_type", "location_key", "family", "gmf_freq_mhz", "lat_deg", "lon_deg"]);
            testCase.plan = table(id, [2850; 2865; 2870; 2900; 2800; 2805], [0; 1; 0; 0; 0; 0], ...
                VariableNames=["radar_id", "new_freq_mhz", "released"]);
            t = ["A1"; "A2"; "N1"; "N1"; "A1"; "A2"; "B1"; "N1"; "C1"; "B1"];
            r = ["N1"; "N1"; "A1"; "A2"; "B1"; "B1"; "N1"; "B1"; "E1"; "A1"];
            i0 = [60; 60; 45; 45; 115; 115; 80; 70; 30; NaN];
            df = [10; 30; 10; 30; 70; 30; 60; 60; 5; 70];
            fd = [20; 60; 20; 60; 140; 60; 120; 120; 10; NaN];
            ty = dictionary(id, ["ASR"; "ASR"; "WX"; "ASR"; "ASR"; "ASR"]);
            testCase.ev = table(t, r, ty(t), ty(r), [25; 25; 18; 18; NaN; NaN; 35; 30; 10; 0], df, 10*ones(10, 1), i0, fd, i0 - fd, ...
                VariableNames=["tx_serial", "rx_serial", "tx_type", "rx_type", "delta_f_calculated_mhz", "delta_f_current_mhz", ...
                "in_db", "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"]);
            g = (0:50)';
            c = cell(4, 1); k = 0;
            for a = ["ASR", "WX"]
                for b = ["ASR", "WX"]
                    k = k + 1;
                    c{k} = table(repmat(a, 51, 1), repmat(b, 51, 1), g, 2*g, VariableNames=["tx_type", "rx_type", "delta_f_mhz", "fdr_db"]);
                end
            end
            testCase.curves = vertcat(c{:});
            testCase.edges = table(["A1"; "A1"; "B1"; "C1"; "N1"], ["N1"; "B1"; "N1"; "E1"; "B1"], [20; 50; 30; 10; 30], ...
                [true; false; false; false; false], VariableNames=["tx", "rx", "required_mhz", "radar_capped"]);
        end
    end

    methods (Test)
        function pairsAboveTheCriterion(testCase)
            [T, ~, S] = plan_interference_check_rev1([], testCase.plan, testCase.gmf, testCase.ev, testCase.curves, edges=testCase.edges);
            T = sortrows(T, ["tx_serial", "rx_serial"]);
            testCase.verifyEqual(T.tx_serial + ">" + T.rx_serial, ["A1>B1"; "A1>N1"; "B1>N1"; "C1>E1"]);
            testCase.verifyEqual(T.i_n_plan_db, [15; 20; 20; 20], AbsTol=1e-9);
            testCase.verifyEqual(T.excess_db, [5; 10; 10; 10], AbsTol=1e-9);
            testCase.verifyEqual(T.i_n_today_db, [55; 40; -40; 20], AbsTol=1e-9);
            testCase.verifyEqual(T.against_today, ["better"; "better"; "worse"; "same"]);
            testCase.verifyEqual(T.cause, ["no_separation_works"; "todays_separation"; "ceiling"; "both_stay"]);
            testCase.verifyEqual(T.planned_mhz, [50; 20; 30; 5]);
            testCase.verifyEqual(T.today_min_mhz, [30; 10; 60; 5]);
            % 1 deg of latitude at 40 N is about 111.0 km (A1 to B1).
            testCase.verifyEqual(T.distance_km(1), 111.0, AbsTol=0.2);
            % Six pairs on the air have an I/N; today N1>A1 (25), A>N (40),
            % A>B (55) and C1>E1 (20) are above 10, at A, N, B and E.
            testCase.verifyEqual([S.n_radars, S.n_pairs_checked, S.n_above, S.n_radars_above], [5, 6, 4, 3]);
            testCase.verifyEqual([S.n_better, S.n_same, S.n_worse, S.n_above_today, S.n_radars_above_today], [2, 1, 1, 4, 4]);
            testCase.verifyEqual([S.n_no_separation_works, S.n_todays_separation, S.n_ceiling, S.n_capped, S.n_both_stay, S.n_below_used], [1, 1, 1, 0, 1, 0]);
            testCase.verifyEqual([S.max_i_n_db, S.max_excess_db, S.in_db], [20, 10, 10], AbsTol=1e-9);
        end

        function aMovedPairCloserThanItsSeparationIsAPlanFailure(testCase)
            % E1 now comes from 2806 MHz, so C1>E1 (5 MHz against 10
            % given) is the plan's own miss.
            g = testCase.gmf; g.gmf_freq_mhz(6) = 2806;
            [T, ~, S] = plan_interference_check_rev1([], testCase.plan, g, testCase.ev, testCase.curves, edges=testCase.edges);
            testCase.verifyEqual(T.cause(T.tx_serial == "C1"), "below_used");
            testCase.verifyEqual([S.n_both_stay, S.n_below_used], [0, 1]);
        end

        function everyReceiverHasARow(testCase)
            [~, R] = plan_interference_check_rev1([], testCase.plan, testCase.gmf, testCase.ev, testCase.curves);
            R = sortrows(R, "rx_serial");
            testCase.verifyEqual(R.rx_serial, ["A1"; "B1"; "C1"; "E1"; "N1"]);
            testCase.verifyEqual(R.n_checked, [1; 2; 0; 1; 2]);
            testCase.verifyEqual(R.n_above, [0; 1; 0; 1; 2]);
            testCase.verifyEqual(R.worst_i_n_db, [5; 15; NaN; 20; 20], AbsTol=1e-9);
            testCase.verifyEqual(R.worst_i_n_today_db, [25; 55; NaN; 20; 40], AbsTol=1e-9);
            testCase.verifyEqual(R.n_above_worse, [0; 0; 0; 0; 1]);
        end

        function aReleasedRecordNeverCounts(testCase)
            % Only A2, released, has an I/N into N1 (150, so 50 even at the
            % curve's last point, 100 dB).
            testCase.ev.i_n_no_fdr_db(1) = NaN;
            testCase.ev.i_n_no_fdr_db(2) = 150;
            T = plan_interference_check_rev1([], testCase.plan, testCase.gmf, testCase.ev, testCase.curves);
            testCase.verifyEqual(nnz(startsWith(T.tx_serial, "A") & T.rx_serial == "N1"), 0);
        end

        function twoFrequencyRadarCountsOnceAtItsWorstRecord(testCase)
            % A2 stays on the air at 2880: 10 MHz from N1, 60-20 = 40, worse
            % than A1's 20. Still one pair for A>N.
            p = testCase.plan; p.released(2) = 0; p.new_freq_mhz(2) = 2880;
            T = plan_interference_check_rev1([], p, testCase.gmf, testCase.ev, testCase.curves, edges=testCase.edges);
            k = T.rx_serial == "N1" & startsWith(T.tx_serial, "A");
            testCase.verifyEqual(nnz(k), 1);
            testCase.verifyEqual(T.tx_serial(k), "A2");
            testCase.verifyEqual(T.i_n_plan_db(k), 40, AbsTol=1e-9);
        end

        function pastTheLastCurvePointTheLastValueHolds(testCase)
            % B1 at 2930 is 80 MHz from A1: FDR stays 100, so 115-100 = 15.
            p = testCase.plan; p.new_freq_mhz(4) = 2930;
            T = plan_interference_check_rev1([], p, testCase.gmf, testCase.ev, testCase.curves);
            testCase.verifyEqual(T.i_n_plan_db(T.tx_serial == "A1" & T.rx_serial == "B1"), 15, AbsTol=1e-9);
        end

        function aPlanThatMeetsTheCriterion(testCase)
            e = testCase.ev; e.i_n_no_fdr_db = e.i_n_no_fdr_db - 200; e.i_n_current_db = e.i_n_current_db - 200;
            [T, ~, S] = plan_interference_check_rev1([], testCase.plan, testCase.gmf, e, testCase.curves, edges=testCase.edges);
            testCase.verifyEqual(height(T), 0);
            testCase.verifyEqual([S.n_above, S.n_radars_above, S.n_pairs_checked, S.n_above_today], [0, 0, 6, 0]);
        end

        function wrongInputsStop(testCase)
            c = testCase.curves; c.fdr_db = c.fdr_db + 0.5;           % curves from other inputs
            f = @(p, g, c) plan_interference_check_rev1([], p, g, testCase.ev, c);
            testCase.verifyError(@() f(testCase.plan, testCase.gmf, c), "retune:planInterference");
            testCase.verifyError(@() f(testCase.plan, testCase.gmf, testCase.curves(testCase.curves.tx_type == "ASR", :)), "retune:planInterference");
            testCase.verifyError(@() f(testCase.plan, testCase.gmf(2:end, :), testCase.curves), "retune:planInterference");
            p = testCase.plan; p.new_freq_mhz(1) = NaN;
            testCase.verifyError(@() f(p, testCase.gmf, testCase.curves), "retune:planInterference");
        end

        function writesFilesAndOneSummaryLine(testCase)
            d = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            rd = fullfile(d, "run1"); mkdir(rd);
            writetable(testCase.plan, fullfile(rd, "plan_run1.csv"));
            writetable(testCase.edges, fullfile(rd, "edges_run1.csv"));
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.ev, fullfile(d, "lb_evaluated.csv"));
            gzip(fullfile(d, "lb_evaluated.csv")); delete(fullfile(d, "lb_evaluated.csv"));
            writelines(["run_id: run1"; "separation check: all_pass 1, failing 0"; "last line"], fullfile(rd, "run_summary.txt"));
            go = @() retune_plan_interference_rev1([], run_dir=rd, eval_csv=fullfile(d, "lb_evaluated.csv"), ...
                gmf_file=fullfile(d, "clean.csv"), curves=testCase.curves);
            go(); S = go();                                            % the second call replaces the line
            testCase.verifyEqual(S.n_above, 4);
            L = readlines(fullfile(rd, "run_summary.txt"), EmptyLineRule="skip");
            testCase.verifyEqual(numel(L), 4);
            testCase.verifySubstring(L(3), "NOT MET at 3 of 5 radars (4 of 6 radar pairs checked), by up to 10.0 dB");
            testCase.verifySubstring(L(3), "2 better, 1 the same, 1 worse");
            testCase.verifyEqual(height(readtable(fullfile(rd, "plan_interference_run1.csv"))), 4);
            testCase.verifyEqual(height(readtable(fullfile(rd, "plan_interference_radars_run1.csv"))), 5);
            C = readtable(fullfile(rd, "plan_interference_summary_run1.csv"));
            testCase.verifyEqual([C.n_above, C.n_radars_above, C.n_worse], [4, 3, 1]);
        end
    end
end
