classdef test_plan_aggregate_rev1 < matlab.unittest.TestCase
    %TEST_PLAN_AGGREGATE_REV1 Aggregate I/N of a finished plan, summed over every other radar.
    %   Made-up radars. FDR is 1 dB per MHz, 0 to 100 MHz, held past it.
    %   New frequencies: V 2850, A 2860, B 2840, C 2850, D1 2870, D2 2880.
    %   Today: V 2750, A 2750, B 2720, C 2900, D1 2800, D2 2760.
    %   I/N into V, by hand (before FDR, minus path loss change, minus FDR):
    %     plan   A 14-4-10 = 0; B 14-4-10 = 0; C -40-4-0 = -44;
    %            D1 10-4-20 = -14, D2 10-0-30 = -20: radar D counts at -14
    %     today  A 14-4-0 = 10; B 14-4-30 = -20; C -40-4-100 = -144;
    %            D1 10-4-50 = -44, D2 10-0-10 = 0: radar D counts at 0
    %   V into A: plan 5-4-10 = -9.
    %   Duty cycle: type P 0.1 (A, D, V), type Q 0.01 (B, C).

    properties
        plan
        gmf
        ev
        curves
        duty
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function inputs(testCase)
            id = ["V"; "A"; "B"; "C"; "D1"; "D2"];
            ty = dictionary(id, ["P"; "P"; "Q"; "Q"; "P"; "P"]);
            testCase.gmf = table(id, [1; 2; 3; 4; 5; 5], ty(id), ["LV"; "LA"; "LB"; "LC"; "LD"; "LD"], ...
                ["ATC"; "ATC"; "WX"; "WX"; "ATC"; "ATC"], [2750; 2750; 2720; 2900; 2800; 2760], strings(6, 1), ...
                VariableNames=["gmf_serial", "site_id", "radar_type", "location_key", "family", "gmf_freq_mhz", "not_simultaneous_group"]);
            testCase.plan = table(id, [2850; 2860; 2840; 2850; 2870; 2880], zeros(6, 1), VariableNames=["radar_id", "new_freq_mhz", "released"]);
            t = ["A"; "B"; "C"; "D1"; "D2"; "V"; "B"];
            r = ["V"; "V"; "V"; "V"; "V"; "A"; "A"];
            i0 = [14; 14; -40; 10; 10; 5; NaN];             % B into A: outside the screen
            testCase.ev = table(t, r, ty(t), ty(r), i0, [0; 30; 100; 50; 10; 0; 30], [4; 4; 4; 4; 0; 4; NaN], ...
                VariableNames=["tx_serial", "rx_serial", "tx_type", "rx_type", "i_n_no_fdr_db", "fdr_current_db", "pathloss_change_db"]);
            g = (0:100)';
            c = cell(4, 1); k = 0;
            for a = ["P", "Q"]
                for b = ["P", "Q"]
                    k = k + 1;
                    c{k} = table(repmat(a, 101, 1), repmat(b, 101, 1), g, g, VariableNames=["tx_type", "rx_type", "delta_f_mhz", "fdr_db"]);
                end
            end
            testCase.curves = vertcat(c{:});
            testCase.duty = table(["P"; "Q"], [0.1; 0.01], VariableNames=["radar_type", "duty"]);
        end
    end

    methods (Access = private)
        function [R, S] = check(testCase, level)
            [R, S] = plan_aggregate_check_rev1([], testCase.plan, testCase.gmf, testCase.ev, testCase.curves, testCase.duty, level);
        end
    end

    methods (Test)
        function sumsThePowersOfEveryOtherRadar(testCase)
            R = testCase.check(2);
            testCase.verifyEqual(R.rx_serial, ["A"; "B"; "C"; "D1"; "V"]);      % one row per radar on the air
            v = R(R.rx_serial == "V", :);
            s = 1 + 1 + 10^-4.4 + 10^-1.4;                   % A, B, C, D
            testCase.verifyEqual(v.n_interferers, 4);
            testCase.verifyEqual(v.largest_db, 0, AbsTol=1e-9);
            testCase.verifyEqual(v.aggregate_db, 10*log10(s), AbsTol=1e-9);
            testCase.verifyEqual(v.sum_adds_db, 10*log10(s), AbsTol=1e-9);
            testCase.verifyEqual(v.n_for_90pct, 2);          % A 0.49, then B 0.98
            testCase.verifyEqual(v.today_db, 10*log10(10 + 10^-2 + 10^-14.4 + 1), AbsTol=1e-9);
            a = R(R.rx_serial == "A", :);
            testCase.verifyEqual([a.n_interferers, a.aggregate_db, a.sum_adds_db], [1, -9, 0], AbsTol=1e-9);
        end

        function averagePowerUsesTheTransmitterDutyCycle(testCase)
            R = testCase.check(2);
            v = R(R.rx_serial == "V", :);
            testCase.verifyEqual(v.aggregate_average_db, 10*log10(0.1 + 0.01 + 0.01*10^-4.4 + 0.1*10^-1.4), AbsTol=1e-9);
            testCase.verifyEqual(v.largest_average_db, -10, AbsTol=1e-9);
        end

        function saysWhyARadarIsOver(testCase)
            % The sum at V is 3.10 dB and its largest interferer 0 dB.
            [R, S] = testCase.check(2);
            testCase.verifyEqual(R.peak_status(R.rx_serial == "V"), "sum_only");
            testCase.verifyEqual(R.peak_status(R.rx_serial == "A"), "met");
            testCase.verifyEqual(R.peak_status(R.rx_serial == "B"), "met");      % nothing reaches B
            testCase.verifyEqual([S.n_radars, S.n_peak_one_interferer, S.n_peak_sum_only], [5, 0, 1]);
            R = testCase.check(-6);
            testCase.verifyEqual(R.peak_status(R.rx_serial == "V"), "one_interferer");
            testCase.verifyEqual(R.average_status(R.rx_serial == "V"), "met");   % -9.4 dB
            R = testCase.check(-9);                            % A sits at -9: at the level passes
            testCase.verifyEqual(R.peak_status(R.rx_serial == "A"), "met");
        end

        function namesTheLargestContributors(testCase)
            R = testCase.check(2);
            c = split(R.top_contributors(R.rx_serial == "V"), "; ");
            testCase.verifyEqual(numel(c), 4);
            testCase.verifyEqual(sort(extractBefore(c(1:2), " (")), ["A"; "B"]);
            testCase.verifyEqual(c(3), "D1 (2.0%)");         % 0.0398/2.0399
        end

        function radarsThatNeverOperateTogetherCountOnce(testCase)
            testCase.gmf.not_simultaneous_group(2:3) = "g1";                     % A and B
            R = testCase.check(2);
            v = R(R.rx_serial == "V", :);
            testCase.verifyEqual(v.aggregate_db, 10*log10(1 + 10^-4.4 + 10^-1.4), AbsTol=1e-9);
            testCase.verifyEqual(v.today_db, 10*log10(10 + 10^-14.4 + 1), AbsTol=1e-9);
            testCase.verifyEqual(v.n_interferers, 3);
        end

        function radarsThatNeverOperateTogetherDontCountAtEachOther(testCase)
            testCase.gmf.not_simultaneous_group([1 2]) = "g1";                   % V and A
            R = testCase.check(2);
            testCase.verifyEqual(R.aggregate_db(R.rx_serial == "V"), 10*log10(1 + 10^-4.4 + 10^-1.4), AbsTol=1e-9);
            testCase.verifyEqual(R.n_interferers(R.rx_serial == "A"), 0);        % only V reached A
            testCase.verifyTrue(isnan(R.aggregate_db(R.rx_serial == "A")));
        end

        function releasedRecordsAreOffTheAirInThePlanOnly(testCase)
            testCase.plan.released(5) = 1; testCase.plan.new_freq_mhz(5) = NaN;  % D1
            R = testCase.check(2);
            v = R(R.rx_serial == "V", :);
            testCase.verifyEqual(v.aggregate_db, 10*log10(2 + 10^-4.4 + 10^-2), AbsTol=1e-9);
            testCase.verifyEqual(v.today_db, 10*log10(10 + 10^-2 + 10^-14.4 + 1), AbsTol=1e-9);
        end

        function theChangeComparesTheSameRecords(testCase)
            % D2 released: today it counts at 0 with every record, and D1 at
            % -44 with only the records the plan keeps.
            testCase.plan.released(6) = 1;
            [R, S] = testCase.check(2);
            v = R(R.rx_serial == "V", :);
            same = 10*log10(10 + 10^-2 + 10^-14.4 + 10^-4.4);
            testCase.verifyEqual(v.today_db, 10*log10(10 + 10^-2 + 10^-14.4 + 1), AbsTol=1e-9);
            testCase.verifyEqual(v.today_same_records_db, same, AbsTol=1e-9);
            testCase.verifyEqual(v.change_db, 10*log10(2 + 10^-4.4 + 10^-1.4) - same, AbsTol=1e-9);
            % Five records on the air at five radars: 20 directed pairs, of
            % which A, B, C, D1 into V and V into A have an I/N.
            testCase.verifyEqual([S.n_pairs_summed, S.n_pairs_not_summed], [5, 15]);
        end

        function averagePowerNamesItsOwnContributors(testCase)
            % 1.0 and 0.0398 at duty 0.1; 1.0 at 0.01: A 0.1, B 0.01, D 0.00398.
            R = testCase.check(2);
            c = split(R.top_contributors_average(R.rx_serial == "V"), "; ");
            testCase.verifyEqual(extractBefore(c, " ("), ["A"; "B"; "D1"; "C"]);
        end

        function aReceiverWithTwoFrequenciesCountsAtItsWorse(testCase)
            % V2 at 2880, 20 MHz from A: only A reaches it, at 14-4-20 = -10.
            g = testCase.gmf(1, :); g.gmf_serial = "V2"; g.gmf_freq_mhz = 2700;
            testCase.gmf = [testCase.gmf; g];
            testCase.plan = [testCase.plan; {"V2", 2880, 0}];
            e = testCase.ev(1, :); e.rx_serial = "V2"; e.fdr_current_db = 50;
            testCase.ev = [testCase.ev; e];
            R = testCase.check(2);
            testCase.verifyEqual(height(R), 5);
            testCase.verifyEqual(R.aggregate_db(R.rx_serial == "V"), 10*log10(2 + 10^-4.4 + 10^-1.4), AbsTol=1e-9);
            % V2 at 2869, 9 MHz from A: one interferer at 14-4-9 = 1, under
            % V's sum of 3.10 and over V's largest of 0.
            testCase.plan.new_freq_mhz(7) = 2869;
            R = testCase.check(0.5);
            v = R(R.rx_serial == "V", :);
            testCase.verifyEqual([v.largest_db, v.aggregate_db, v.sum_adds_db], [1, [1 1]*10*log10(2 + 10^-4.4 + 10^-1.4)], AbsTol=1e-9);  % V's own largest is 0
            testCase.verifyEqual(v.peak_status, "one_interferer");
        end

        function badInputStops(testCase)
            e = testCase.ev; e.pathloss_change_db(1) = NaN;
            f = @(ev, d) plan_aggregate_check_rev1([], testCase.plan, testCase.gmf, ev, testCase.curves, d, -6);
            testCase.verifyError(@() f(e, testCase.duty), "retune:planAggregate");
            testCase.verifyError(@() f(testCase.ev, testCase.duty(1, :)), "retune:planAggregate");
            d = testCase.duty; d.duty(1) = 1.2;
            testCase.verifyError(@() f(testCase.ev, d), "retune:planAggregate");
            testCase.verifyError(@() f(removevars(testCase.ev, "fdr_current_db"), testCase.duty), "retune:planAggregate");
        end

        function writesTheFilesOfARun(testCase)
            % The wrapper takes the path loss change from the path loss file:
            % 50 percent minus the link budget's own value.
            d = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            rd = fullfile(d, "r1"); mkdir(rd);
            writetable(testCase.plan, fullfile(rd, "plan_r1.csv"));
            writetable(testCase.gmf, fullfile(d, "gmf.csv"));
            writetable(removevars(testCase.ev, "pathloss_change_db"), fullfile(d, "ev.csv"));
            pl = table(testCase.ev.tx_serial, testCase.ev.rx_serial, 150*ones(7, 1), 150 + testCase.ev.pathloss_change_db, ...
                VariableNames=["tx_serial", "rx_serial", "pathloss_db", "pathloss_db_r50"]);
            pl = pl([7 1 2 3 4 5 6], :);                     % another order than the evaluated pairs
            S = retune_plan_aggregate_rev1([], run_dir=rd, eval_csv=fullfile(d, "ev.csv"), gmf_file=fullfile(d, "gmf.csv"), ...
                pathloss=pl, curves=testCase.curves, duty=testCase.duty, reliability_pct=50, level_db=-6);
            testCase.verifyEqual(S.n_radars, 5);
            R = readtable(fullfile(rd, "plan_aggregate_radars_r1.csv"), TextType="string");
            testCase.verifyEqual(R.aggregate_db(R.rx_serial == "V"), 10*log10(2 + 10^-4.4 + 10^-1.4), AbsTol=1e-3);
            T = readtable(fullfile(rd, "plan_aggregate_summary_r1.csv"), TextType="string");
            testCase.verifyEqual([T.reliability_pct, T.level_db], [50, -6]);
            % A pair in the screen with no path loss stops the run.
            testCase.verifyError(@() retune_plan_aggregate_rev1([], run_dir=rd, eval_csv=fullfile(d, "ev.csv"), gmf_file=fullfile(d, "gmf.csv"), ...
                pathloss=pl(3:end, :), curves=testCase.curves, duty=testCase.duty, reliability_pct=50, level_db=-6), "retune:planAggregate");
        end
    end
end
