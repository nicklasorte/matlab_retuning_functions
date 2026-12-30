classdef test_retune_step2_gain_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP2_GAIN_REV1 Step 2b on the made-up laydown
    %   (retune_test_laydown_rev1): one gain table per radar type, cached by
    %   the input hash, and a gain for every free-space pair at its pair
    %   percentile. The gain values themselves come from mutual_antenna_gain
    %   (tested there); here they're checked for coverage and consistency.

    properties
        L
        tmp
        C
    end

    methods (TestClassSetup)
        function make_laydown(testCase)
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.L = retune_test_laydown_rev1(testCase, testCase.tmp);
            w = warning("off", "mag_pair:equalRates");    % two ATC types at the same rotation rate (made-up fixture)
            testCase.addTeardown(@warning, w);
            testCase.C = retune_test_chain_rev1(testCase.L, testCase.tmp, "gain");
        end
    end

    methods (Test)
        function gainForEveryFreeSpacePair(testCase)
            q = read_split_csv_rev1([], testCase.C.mag);
            testCase.verifyEqual(testCase.C.mag, fullfile(testCase.tmp, "step2", "step2_mag_t.csv"));
            testCase.verifyEqual(height(q), 16);                       % the 16 free-space pairs; colocated pairs need no gain
            testCase.verifyTrue(all(q.category == "free_space"));
            testCase.verifyEqual(q.pct, repmat(99, 16, 1));            % fixture pair inputs: 99 percent for every pair
            testCase.verifyTrue(all(isfinite(q.mag_dbi)));
            % Same type pair and same angles give the same gain: the two
            % ASR-9 records to either ASR-11 record are one geometry.
            ab = q.tx_type == "ASR-9" & q.rx_type == "ASR-11";
            testCase.verifyEqual(nnz(ab), 4);
            testCase.verifyEqual(numel(unique(q.mag_dbi(ab))), 1);
            testCase.verifyTrue(isfile(fullfile(testCase.tmp, "step2", "step2_mag_lookup_t.csv")));
        end

        function tablesCachedByHash(testCase)
            % Grid by hand: angles within +-1.123 deg, padded 0.2 deg (1.323)
            % and snapped outward to 0.5 deg: -1.5 to 1.5 deg. One cached file per type.
            mag_commit = testCase.L.deps.ref(testCase.L.deps.name == "mutual_antenna_gain");
            files = strings(3, 1);
            for k = 1:3
                files(k) = retune_gain_table_file_rev1(testCase.C.mag_cache, mag_commit, testCase.L.gain_types(k), ...
                    "roc_spec", -1.5:0.5:1.5);
                testCase.verifyTrue(isfile(files(k)), "no cached table for " + testCase.L.gain_types(k));
            end
            testCase.verifyEqual(numel(dir(fullfile(testCase.C.mag_cache, "*.mat"))), 3);
            stamp = arrayfun(@(f) dir(f).datenum, files);
            % A second run reads all three from the cache (no file is
            % written again) and gives the same gains.
            w = warning("off", "mag_pair:equalRates");
            c = onCleanup(@() warning(w));
            g = testCase.L.grid;
            d = fullfile(testCase.tmp, "again");
            mkdir(d);
            copyfile(fullfile(testCase.tmp, "step2", "step2_pathloss_t*"), d);
            f2 = retune_step2_gain_rev1([], testCase.L.env, pathloss_csv=fullfile(d, "step2_pathloss_t.csv"), ...
                config_dir=testCase.L.config_dir, types=testCase.L.gain_types, models=testCase.L.gain_models, ...
                nexrad_pattern=g.nexrad_pattern, el_step_deg=g.el_step_deg, el_round_deg=g.el_round_deg, ...
                el_pad_deg=g.el_pad_deg, cache_dir=testCase.C.mag_cache, out_folder=d);
            testCase.verifyEqual(arrayfun(@(f) dir(f).datenum, files), stamp);
            testCase.verifyEqual(numel(dir(fullfile(testCase.C.mag_cache, "*.mat"))), 3);
            testCase.verifyEqual(read_split_csv_rev1([], f2).mag_dbi, read_split_csv_rev1([], testCase.C.mag).mag_dbi);
        end

        function peakGainInTheModel(testCase)
            % "asr11@31": the ASR-11 table with a 31 dBi peak, in its own
            % cache file, so the 34 dBi table isn't used in its place. The
            % main beam sits on the horizon, so the table's highest gain
            % falls by 3 dB.
            g = testCase.L.grid;
            d = fullfile(testCase.tmp, "peak");
            mkdir(d);
            copyfile(fullfile(testCase.tmp, "step2", "step2_pathloss_t*"), d);
            w = warning("off", "mag_pair:equalRates");
            c = onCleanup(@() warning(w));
            before = string({dir(fullfile(testCase.C.mag_cache, "gain_table_asr11_*.mat")).name});
            f = retune_step2_gain_rev1([], testCase.L.env, pathloss_csv=fullfile(d, "step2_pathloss_t.csv"), ...
                config_dir=testCase.L.config_dir, types=testCase.L.gain_types, models=["asr9"; "asr11@31"; "nexrad"], ...
                nexrad_pattern=g.nexrad_pattern, el_step_deg=g.el_step_deg, el_round_deg=g.el_round_deg, ...
                el_pad_deg=g.el_pad_deg, cache_dir=testCase.C.mag_cache, out_folder=d);
            after = string({dir(fullfile(testCase.C.mag_cache, "gain_table_asr11_*.mat")).name});
            new = setdiff(after, before);
            testCase.verifyEqual(numel(new), 1);
            top = @(name) max(load(fullfile(testCase.C.mag_cache, name)).Tk.gmax_tx, [], "all");
            testCase.verifyEqual(top(before(1)) - top(new), 3, AbsTol=0.05);
            a = read_split_csv_rev1([], testCase.C.mag);
            b = read_split_csv_rev1([], f);
            is11 = a.tx_type == "ASR-11" | a.rx_type == "ASR-11";
            testCase.verifyEqual(b.mag_dbi(~is11), a.mag_dbi(~is11));      % other radars don't change
            testCase.verifyLessThanOrEqual(b.mag_dbi(is11), a.mag_dbi(is11));
            testCase.verifyTrue(any(b.mag_dbi(is11) < a.mag_dbi(is11) - 1));
        end

        function oneModelPerType(testCase)
            g = testCase.L.grid;
            testCase.verifyError(@() retune_step2_gain_rev1([], testCase.L.env, pathloss_csv=testCase.C.pathloss, ...
                config_dir=testCase.L.config_dir, types=testCase.L.gain_types, models=["asr9"; "asr11"], ...
                nexrad_pattern=g.nexrad_pattern, el_step_deg=g.el_step_deg, el_round_deg=g.el_round_deg, ...
                el_pad_deg=g.el_pad_deg, cache_dir=testCase.C.mag_cache, out_folder=fullfile(testCase.tmp, "step2")), ...
                "retune:gainInputs");
        end
    end
end
