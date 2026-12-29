classdef test_retune_step2_pathloss_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP2_PATHLOSS_REV1 Step 2a on the made-up laydown
    %   (retune_test_laydown_rev1): every pair is under 1 km, so path loss is
    %   free space and no terrain is read. The ITM branch (run_rx_pieces_rev1
    %   with terrain) isn't covered here.
    %
    %   Free-space loss by hand: 32.45 + 20 log10(2700 MHz) + 20 log10(d km).
    %   Site A to site B: d = 0.005 deg of latitude, about 0.555 km, so
    %   32.45 + 68.627 - 5.115 = 95.96 dB. Site A (20 m) to site B (15 m):
    %   takeoff atand(-5 m / 555 m) = -0.516 deg at the transmitter.

    properties
        L
        tmp
        clean
    end

    methods (TestClassSetup)
        function make_laydown(testCase)
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.L = retune_test_laydown_rev1(testCase, testCase.tmp);
            C = retune_test_chain_rev1(testCase.L, testCase.tmp, "clean");
            testCase.clean = C.clean;
        end
    end

    methods
        function f = run_pl(testCase, run_id, varargin)
            L_ = testCase.L;
            args = [{"radar_csv", testCase.clean, "config_dir", L_.config_dir, "dropped_margin_db", 20, ...
                "cache_dir", fullfile(testCase.tmp, "cache"), "out_folder", fullfile(testCase.tmp, "step2"), ...
                "run_id", run_id}, varargin];
            f = retune_step2_pathloss_rev1([], L_.env, args{:});
        end
    end

    methods (Test)
        function freeSpaceLossAndAngles(testCase)
            f = testCase.run_pl("a", states=strings(1, 0));
            testCase.verifyEqual(f, fullfile(testCase.tmp, "step2", "step2_pathloss_a.csv"));
            p = read_split_csv_rev1([], f);
            testCase.verifyEqual(height(p), 20);                               % 5 records: 5*4 directed pairs
            testCase.verifyEqual(nnz(p.category == "colocated"), 4);           % A1<->A2, B1<->B2
            testCase.verifyEqual(nnz(p.category == "free_space"), 16);
            testCase.verifyEqual(nnz(p.category == "itm"), 0);
            fs = p.category == "free_space";
            % Every free-space row: the formula above, with its own distance.
            testCase.verifyEqual(p.pathloss_db(fs), 32.45 + 20*log10(2700) + 20*log10(p.distance_km(fs)), AbsTol=1e-9);
            ab = p.tx_serial == "FAA 000101" & p.rx_serial == "FAA 000103";
            testCase.verifyEqual(p.distance_km(ab), 0.555, AbsTol=0.002);      % 0.005 deg x 111 km/deg
            testCase.verifyEqual(p.pathloss_db(ab), 95.96, AbsTol=0.02);       % by hand above
            testCase.verifyEqual(p.elev_tx_deg(ab), atand(-5/555), AbsTol=0.005);   % -0.516 deg
            testCase.verifyEqual(p.elev_rx_deg(ab), -p.elev_tx_deg(ab));            % mirror angle
            ac = p.tx_serial == "FAA 000101" & p.rx_serial == "C   000105";
            testCase.verifyEqual(p.distance_km(ac), 0.526, AbsTol=0.003);      % 0.006 deg x 111 x cos 38 deg = 0.525 km
            testCase.verifyEqual(p.elev_tx_deg(ac), atand(10/p.distance_km(ac)/1000), AbsTol=1e-9);  % 20 m to 30 m: +10 m
            testCase.verifyTrue(all(isnan(p.pathloss_db(p.category == "colocated"))));   % no loss on colocated pairs
            % The ITM lookup file: one row per ITM path, so none here.
            itm = readtable(fullfile(testCase.tmp, "step2", "step2_itm_pathloss_a.csv"), TextType="string");
            testCase.verifyEqual(height(itm), 0);
        end

        function radarsThatNeverRunTogetherHaveNoPair(testCase)
            % A1, A2, B1, B2 in one group: 4*3 = 12 of the 20 directed
            % pairs drop out, leaving C with each of the four, both ways: 8.
            % 700 records of another state come first, so the group column
            % looks blank to readtable, as it does with a real table.
            T = readtable(testCase.clean, setvartype(detectImportOptions(testCase.clean, Delimiter=","), "not_simultaneous_group", "string"));
            T.not_simultaneous_group = repmat("", height(T), 1);
            T.not_simultaneous_group(startsWith(string(T.gmf_serial), "FAA")) = "ATC|VA|MADE UP";
            F = repmat(T(string(T.gmf_serial) == "C   000105", :), 700, 1);
            F.state = repmat({'ZZ'}, 700, 1);
            F.gmf_serial = cellstr("Z   " + (1000:1699)');
            f = fullfile(testCase.tmp, "clean_group.csv");
            writetable([F; T], f);
            p = read_split_csv_rev1([], testCase.run_pl("g", radar_csv=f, states="VA"));
            testCase.verifyEqual(height(p), 8);
            testCase.verifyTrue(all(xor(p.tx_serial == "C   000105", p.rx_serial == "C   000105")));
        end

        function statesNameTheRun(testCase)
            % A state list adds _partial_<states> to the run id.
            f = testCase.run_pl("b", states="VA");
            testCase.verifyEqual(f, fullfile(testCase.tmp, "step2", "step2_pathloss_b_partial_VA.csv"));
            testCase.verifyEqual(height(read_split_csv_rev1([], f)), 20);       % all five records are in VA
        end

        function extraReliabilitiesAddColumns(testCase)
            % Reliabilities [10 50] (run setting 50 in the fixture): one
            % column each; free space doesn't depend on reliability, so both
            % equal pathloss_db.
            f = testCase.run_pl("c", states=strings(1, 0), extra_reliabilities=10);
            p = read_split_csv_rev1([], f);
            fs = p.category == "free_space";
            testCase.verifyEqual(p.pathloss_db_r10(fs), p.pathloss_db(fs));
            testCase.verifyEqual(p.pathloss_db_r50(fs), p.pathloss_db(fs));
        end

        function lookupGivesTheSameTable(testCase)
            % With the ITM file of an earlier run as pathloss_lookup, the
            % pair table is the same (no ITM rows to look up here).
            f1 = testCase.run_pl("d", states=strings(1, 0));
            p1 = read_split_csv_rev1([], f1);
            f2 = testCase.run_pl("e", states=strings(1, 0), ...
                pathloss_lookup=fullfile(testCase.tmp, "step2", "step2_itm_pathloss_d.csv"));
            p2 = read_split_csv_rev1([], f2);
            testCase.verifyEqual(p2.pathloss_db, p1.pathloss_db);
            testCase.verifyEqual(p2.elev_tx_deg, p1.elev_tx_deg);
        end

        function dllEngineRefusesSeveralReliabilities(testCase)
            % The SEADLib DLL takes one reliability: cases stop at once.
            testCase.verifyError(@() testCase.run_pl("f", states=strings(1, 0), tf_itm_dll=true, extra_reliabilities=10), ...
                "retune:linkBudgetCases");
        end
    end
end
