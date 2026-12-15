classdef test_retune_step2_baseline_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP2_BASELINE_REV1 Baseline at today's frequencies from the evaluated list.
    %   Made-up records and values only. Hand-worked values:
    %   Victim R1 (2750 MHz, band 2700-2900): interferers T1 at I/N 5 dB and
    %   T2 at 12 dB, both with the pair criterion 10 dB.
    %     worst single-entry 12 dB from T2;
    %     over the pair criterion: T2 only (1); over -6 dB: both (2);
    %     aggregate = 10*log10(10^0.5 + 10^1.2) = 10*log10(3.16228 + 15.84893)
    %               = 10*log10(19.01121) = 12.7901 dB.
    %   Colocated pair T3 -> R1 exceeds its rule: R1 has 1 rule exceedance.
    %   Victim R2 (2950 MHz, band 2900-3100): one interferer at -10 dB
    %   (0 over either criterion; aggregate -10 dB), one pair outside the
    %   screen (no I/N; not counted).

    properties
        dir
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_files(testCase)
            testCase.dir = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            ev = table((1:5)', ["itm"; "itm"; "colocated"; "itm"; "itm"], ...
                ["icm"; "on_tune_ok"; "colocated"; "on_tune_ok"; "outside_screen"], ...
                [8; 0; 10; 0; 0], ["T2"; "T1"; "T3"; "T4"; "T5"], ["R1"; "R1"; "R1"; "R2"; "R2"], ...
                ["A"; "A"; "A"; "A"; "A"], ["B"; "B"; "B"; "C"; "C"], ...
                [2755; 2780; 2745; 2990; 2700], [2750; 2750; 2750; 2950; 2950], ...
                [5; 30; 5; 40; 250], [10; 10; 10; 10; 10], [5; -20; NaN; -50; NaN], [NaN; NaN; NaN; NaN; NaN], ...
                [12; 5; NaN; -10; NaN], [2; -5; NaN; -20; NaN], [true; false; true; false; false], ...
                VariableNames=["pair_id", "category", "basis", "delta_f_calculated_mhz", "tx_serial", "rx_serial", ...
                "tx_type", "rx_type", "tx_gmf_freq_mhz", "rx_gmf_freq_mhz", "delta_f_current_mhz", "in_db", ...
                "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db", "icm_current_db", "current_exceeds"]);
            writetable(ev, fullfile(testCase.dir, "lb_evaluated.csv"));
            radars = table(["T1"; "T2"; "T3"; "T4"; "T5"; "R1"; "R2"], ["A"; "A"; "A"; "A"; "A"; "B"; "C"], ...
                ["X"; "X"; "X"; "X"; "X"; "Y"; "C"], VariableNames=["gmf_serial", "radar_type", "gmf_radar_type"]);
            writetable(radars, fullfile(testCase.dir, "clean.csv"));
        end
    end

    methods (Test)
        function victimsHandWorked(testCase)
            out = testCase.run_it();
            V = readtable(out(2), TextType="string");
            r1 = V(V.rx_serial == "R1", :);
            testCase.verifyEqual(r1.band, "2700-2900");
            testCase.verifyEqual(r1.n_interferers, 2);
            testCase.verifyEqual(r1.worst_i_n_db, 12);
            testCase.verifyEqual(r1.worst_tx_serial, "T2");
            testCase.verifyEqual(r1.n_over_pair, 1);
            testCase.verifyEqual(r1.n_over_m6, 2);
            testCase.verifyEqual(r1.aggregate_i_n_db, 12.7901, "AbsTol", 1e-4);
            testCase.verifyEqual(r1.n_rule_exceed, 1);
            testCase.verifyEqual(r1.rx_gmf_radar_type, "Y");
            r2 = V(V.rx_serial == "R2", :);
            testCase.verifyEqual(r2.band, "2900-3100");
            testCase.verifyEqual(r2.n_interferers, 1);
            testCase.verifyEqual(r2.n_over_pair, 0);
            testCase.verifyEqual(r2.n_over_m6, 0);
            testCase.verifyEqual(r2.aggregate_i_n_db, -10, "AbsTol", 1e-12);
            % The aggregate is never below the worst single entry.
            testCase.verifyTrue(all(V.aggregate_i_n_db >= V.worst_i_n_db - 1e-12 | isnan(V.worst_i_n_db)));
        end

        function pairsCarryEveryCriterion(testCase)
            out = testCase.run_it();
            P = readtable(out(1), TextType="string");
            testCase.verifyEqual(height(P), 4);    % outside-screen pair 5 has no I/N and no rule
            p1 = P(P.pair_id == 1, :);
            testCase.verifyEqual(p1.excess_pair_db, 2);        % 12 - 10
            testCase.verifyEqual(p1.excess_m6_db, 18);         % 12 - (-6)
            testCase.verifyTrue(logical(p1.exceeds_pair));
            testCase.verifyEqual(p1.shortfall_mhz, 3);         % 8 - 5
            p2 = P(P.pair_id == 2, :);
            testCase.verifyFalse(logical(p2.exceeds_pair));
            testCase.verifyTrue(logical(p2.exceeds_m6));       % 5 > -6
            testCase.verifyEqual(p2.shortfall_mhz, 0);
            testCase.verifyEqual(unique(P.i_n_kind), "single-entry; transmitter peak power with average FDR");
        end

        function summaryByTypePairAndBand(testCase)
            out = testCase.run_it();
            S = readtable(out(3), TextType="string");
            s = S(S.band == "2700-2900" & S.tx_type == "A" & S.rx_type == "B", :);
            testCase.verifyEqual(s.n_pairs, 2);
            testCase.verifyEqual(s.n_exceed_pair, 1);
            testCase.verifyEqual(s.median_excess_exceeding_pair_db, 2);
            testCase.verifyEqual(s.n_exceed_m6, 2);
            B = readtable(out(4), TextType="string");
            b = B(B.band == "2700-2900", :);
            testCase.verifyEqual(b.n_victims, 1);
            testCase.verifyEqual(b.n_victims_over_pair, 1);
        end

        function badSettingsStop(testCase)
            testCase.verifyError(@() testCase.run_it(bands="2700"), "retune:baseline");
            testCase.verifyError(@() testCase.run_it(criteria="pair;minus"), "retune:baseline");
        end
    end

    methods
        function out = run_it(testCase, opts)
            arguments
                testCase
                opts.bands (1, 1) string = "2700-2900;2900-3100"
                opts.criteria (1, 1) string = "pair;-6"
            end
            out = retune_step2_baseline_rev1([], struct(allowed_root=""), ...
                eval_csv=fullfile(testCase.dir, "lb_evaluated.csv"), radar_csv=fullfile(testCase.dir, "clean.csv"), ...
                out_folder=testCase.dir, run_id="t", bands=opts.bands, criteria=opts.criteria, ...
                i_n_kind="single-entry; transmitter peak power with average FDR");
        end
    end
end
