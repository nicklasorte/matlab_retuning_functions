classdef test_retune_step2_link_budget_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP2_LINK_BUDGET_REV1 Step 2d on the made-up laydown
    %   (retune_test_laydown_rev1, fixture configuration of
    %   matlab_retuning_linkbudget). At about 0.5 km every free-space pair
    %   is far above any FDR the fixture curves give, so each is unsolvable
    %   and takes the ceiling; colocated pairs take the 10 MHz pair offset.
    %
    %   I/N without FDR by hand (fixture values): transmitter peak power
    %   minus transmitter loss, plus the gain, minus path loss and receiver
    %   loss, minus receiver noise. ASR-9 to ASR-11:
    %   90 - 2 + G - L - 2 + 110.98 dB.

    properties
        L
        tmp
        C
    end

    methods (TestClassSetup)
        function make_laydown(testCase)
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.L = retune_test_laydown_rev1(testCase, testCase.tmp);
            w = warning("off", "mag_pair:equalRates");
            testCase.addTeardown(@warning, w);
            testCase.C = retune_test_chain_rev1(testCase.L, testCase.tmp, "link_budget");
        end
    end

    methods
        function [o1, o2] = run_lb(testCase, varargin)
            args = [{"radar_csv", testCase.C.clean, "config_dir", testCase.L.config_dir, "out_folder", testCase.C.d2, ...
                "run_id", "t", "states", strings(1, 0), "mag_variant", "sync", "in_db_override", NaN, ...
                "separation_ceiling_mhz", 40, "in_kind", "made-up kind", "notes", "made-up note"}, varargin];
            [o1, o2] = retune_step2_link_budget_rev1([], testCase.L.env, args{:});
        end
    end

    methods (Test)
        function ceilingAndPairOffset(testCase)
            d2 = testCase.C.d2;
            testCase.verifyEqual(testCase.C.lb, fullfile(d2, "link_budget_t_sync_cap40.csv"));
            e = readtable(fullfile(d2, "link_budget_t_sync_cap40_evaluated.csv"), TextType="string");
            testCase.verifyEqual(height(e), 20);                                     % every directed pair evaluated
            fs = e.category == "free_space";
            testCase.verifyEqual(e.basis(fs), repmat("icm_unsolvable", 16, 1));
            testCase.verifyEqual(e.delta_f_required_mhz(fs), repmat(40, 16, 1));     % the ceiling
            testCase.verifyTrue(all(e.capped_at_ceiling(fs) == 1));
            testCase.verifyTrue(all(isnan(e.delta_f_calculated_mhz(fs))));         % calculated value kept: none
            testCase.verifyEqual(e.delta_f_required_mhz(~fs), repmat(10, 4, 1));    % colocated: 10 MHz fixture pair offset
            testCase.verifyTrue(all(e.capped_at_ceiling(~fs) == 0));
            m = readtable(testCase.C.lb, TextType="string");
            testCase.verifyEqual(height(m), 20);                                     % every pair above 0 MHz
        end

        function inWithoutFdrByHand(testCase)
            m = readtable(testCase.C.lb, TextType="string");
            k = m.tx_radar_type == "ASR-9" & m.rx_radar_type == "ASR-11";
            testCase.verifyEqual(nnz(k), 4);
            % 90 dBm - 2 dB + gain - path loss - 2 dB - (-110.98 dBm).
            testCase.verifyEqual(m.i_n_no_fdr_db(k), 90 - 2 + m.mac_dbi(k) - m.pathloss_db(k) - 2 + 110.98, AbsTol=1e-6);
            k = m.tx_radar_type == "WSR-88D" & m.rx_radar_type == "ASR-9";
            % 88 dBm - 2 dB + gain - path loss - 2 dB - (-113.99 dBm).
            testCase.verifyEqual(m.i_n_no_fdr_db(k), 88 - 2 + m.mac_dbi(k) - m.pathloss_db(k) - 2 + 113.99, AbsTol=1e-6);
            % The synchronized gain file's method is carried per pair.
            testCase.verifyTrue(all(startsWith(m.mac_method(m.tx_radar_type == "ASR-9" & m.rx_radar_type == "ASR-11"), "synchronized")));
        end

        function companionFiles(testCase)
            [folder, name] = fileparts(testCase.C.lb);
            run = readtable(fullfile(folder, name + "_run.csv"), TextType="string");
            sys = readtable(fullfile(folder, name + "_systems.csv"), TextType="string");
            inp = readtable(fullfile(folder, name + "_in_parameters.csv"), TextType="string");
            testCase.verifyEqual(height(run), 1);
            testCase.verifyEqual(run.notes, "made-up note");
            testCase.verifyEqual(run.run_id, "t");
            testCase.verifyEqual(sort(sys.radar_type), ["ASR-11"; "ASR-9"; "WSR-88D"]);   % three types in the laydown
            % Type pairs with a row: ASR-9<->ASR-11 (2), ATC->NEXRAD (2),
            % NEXRAD->ATC (2), and the colocated ASR-9->ASR-9 and
            % ASR-11->ASR-11 (2): 8.
            testCase.verifyEqual(height(inp), 8);
            testCase.verifyEqual(unique(inp.in_kind), "made-up kind");
        end

        function namesForOverrideAndNoCeiling(testCase)
            % I/N override -3 dB: suffix _inm3. No ceiling: no _cap, and
            % the unsolvable pairs keep NaN.
            o1 = testCase.run_lb(in_db_override=-3);
            testCase.verifyEqual(o1, fullfile(testCase.C.d2, "link_budget_t_sync_cap40_inm3.csv"));
            r = readtable(fullfile(testCase.C.d2, "link_budget_t_sync_cap40_inm3_in_parameters.csv"), TextType="string");
            testCase.verifyEqual(unique(r.in_db), -3);
            [o1, o2] = testCase.run_lb(separation_ceiling_mhz=Inf);
            testCase.verifyEqual(o1, fullfile(testCase.C.d2, "link_budget_t_sync.csv"));
            testCase.verifyEqual(o2, fullfile(testCase.C.d2, "link_budget_t_sync_evaluated.csv"));
            e = readtable(o2, TextType="string");
            testCase.verifyTrue(all(isnan(e.delta_f_required_mhz(e.basis == "icm_unsolvable"))));
            testCase.verifyTrue(all(e.capped_at_ceiling == 0));
        end

        function missingGainFileStops(testCase)
            testCase.verifyError(@() testCase.run_lb(mag_variant="nope"), "retune:linkBudgetInput");
        end
    end
end
