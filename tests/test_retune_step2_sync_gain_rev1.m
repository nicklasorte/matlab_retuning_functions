classdef test_retune_step2_sync_gain_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP2_SYNC_GAIN_REV1 Step 2c on the made-up laydown
    %   (retune_test_laydown_rev1): pairs of radars that rotate in step get
    %   the worst case over the off-axis range; every other pair keeps its
    %   independent-rotation gain; the 180 deg check holds to 0.1 dB.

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
            testCase.C = retune_test_chain_rev1(testCase.L, testCase.tmp, "sync");
        end
    end

    methods
        function f = run_sync(testCase, varargin)
            g = testCase.L.grid;
            args = [{"run_id", "t", "out_folder", testCase.C.d2, "cache_dir", testCase.C.mag_cache, ...
                "sync_types", testCase.L.sync_types, "off_axis_deg", [100 170], "nexrad_pattern", g.nexrad_pattern, ...
                "el_step_deg", g.el_step_deg, "el_pad_deg", g.el_pad_deg, "el_round_deg", g.el_round_deg, ...
                "variant", "chk", "check_type", "ASR-11", "check_dbi", NaN}, varargin];
            f = retune_step2_sync_gain_rev1([], testCase.L.env, args{:});
        end
    end

    methods (Test)
        function syncPairsReplacedOthersKept(testCase)
            q0 = read_split_csv_rev1([], testCase.C.mag);
            q = read_split_csv_rev1([], testCase.C.mag_sync);
            testCase.verifyEqual(testCase.C.mag_sync, fullfile(testCase.C.d2, "step2_mag_t_sync.csv"));
            testCase.verifyEqual(height(q), 16);
            [~, i0] = ismember([q.tx, q.rx], [q0.tx, q0.rx], "rows");
            sync = ismember(q.tx_type, ["ASR-9", "ASR-11"]) & ismember(q.rx_type, ["ASR-9", "ASR-11"]);
            testCase.verifyEqual(nnz(sync), 8);                                   % A1, A2 <-> B1, B2, both directions
            % NEXRAD-end pairs: the independent value, unchanged.
            testCase.verifyEqual(q.mag_dbi(~sync), q0.mag_dbi(i0(~sync)));
            testCase.verifyTrue(all(startsWith(q.mac_method(~sync), "independent rotation")));
            testCase.verifyTrue(all(startsWith(q.mac_method(sync), "synchronized rotation, worst case 100 to 170 deg")));
            testCase.verifyTrue(isfile(fullfile(testCase.C.d2, "step2_mag_lookup_t_sync.csv")));
        end

        function worstCaseCoversTheEndOfTheRange(testCase)
            % The worst case over 100 to 170 deg off axis (made-up range)
            % is at least the value at exactly 170 deg, an end of the range.
            q = read_split_csv_rev1([], testCase.C.mag_sync);
            f170 = testCase.run_sync(off_axis_deg=[170 170], variant="at170");
            q170 = read_split_csv_rev1([], f170);
            sync = startsWith(q.mac_method, "synchronized");
            testCase.verifyGreaterThanOrEqual(q.mag_dbi(sync), q170.mag_dbi(sync) - 1e-9);
        end

        function checkHoldsToATenthOfADecibel(testCase)
            % Reference value at 0 deg and 180 deg off axis, ASR-11 to
            % ASR-11, from mag_sync_type_pairs_rev1 on the cached tables.
            mag_commit = testCase.L.deps.ref(testCase.L.deps.name == "mutual_antenna_gain");
            s = load(retune_gain_table_file_rev1(testCase.C.mag_cache, mag_commit, "ASR-11", "roc_spec", -1.5:0.5:1.5), "Tk");
            tables = table("ASR-11", {s.Tk}, VariableNames=["type", "T"]);
            c = mag_sync_type_pairs_rev1([], table("ASR-11", "ASR-11", 0, 0, ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg"]), tables, el_round_deg=0, off_axis_deg=[180 180]);
            f = testCase.run_sync(check_dbi=c + 0.05);                       % 0.05 dB off: passes
            testCase.verifyTrue(isfile(f));
            testCase.verifyError(@() testCase.run_sync(check_dbi=c + 0.2), "retune:magSync");              % 0.2 dB off: stops
        end

        function missingInputsStop(testCase)
            % No step 2 files for run "zz", and no cached table in an empty
            % cache folder.
            testCase.verifyError(@() testCase.run_sync(run_id="zz"), "retune:linkBudgetInput");
            empty = fullfile(testCase.tmp, "empty_cache");
            mkdir(empty);
            testCase.verifyError(@() testCase.run_sync(cache_dir=empty), "retune:linkBudgetInput");
        end
    end
end
