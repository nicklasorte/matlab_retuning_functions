classdef test_retune_step2_cases_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP2_CASES_REV1 Stage 2g on the made-up laydown
    %   (retune_test_laydown_rev1): every link budget case from one path
    %   loss run, each through the gain, synchronized-gain, and link budget
    %   stages. Two made-up cases:
    %     base  ITM reliability 50 %, NEXRAD-end gain percentile 99 %
    %     hi    ITM reliability 10 %, NEXRAD-end gain percentile 99.9 %,
    %           I/N 0 dB
    %   Free space doesn't depend on reliability, so both cases see the same
    %   path loss; the higher percentile can only raise a NEXRAD-end gain.

    properties
        L
        tmp
        clean
        cases_csv
    end

    methods (TestClassSetup)
        function make_laydown(testCase)
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.L = retune_test_laydown_rev1(testCase, testCase.tmp);
            C = retune_test_chain_rev1(testCase.L, testCase.tmp, "clean");
            testCase.clean = C.clean;
            testCase.cases_csv = fullfile(testCase.tmp, "cases.csv");
            writelines(["case_id,itm_reliability_pct,mac_pct_nexrad_end,in_db,source"
                "base,50,99,,made-up"
                "hi,10,99.9,0,made-up"], testCase.cases_csv);
            w = warning("off", "mag_pair:equalRates");
            testCase.addTeardown(@warning, w);
        end
    end

    methods
        function s = run_cases(testCase, out_folder, varargin)
            L_ = testCase.L;
            g = L_.grid;
            args = [{"radar_csv", testCase.clean, "config_dir", L_.config_dir, "cases_csv", testCase.cases_csv, ...
                "states", strings(1, 0), "dropped_margin_db", 20, "cache_dir", fullfile(testCase.tmp, "cache", "pieces"), ...
                "mag_cache_dir", fullfile(testCase.tmp, "cache", "mag"), "out_folder", out_folder, "run_id", "t", ...
                "gain_types", L_.gain_types, "gain_models", L_.gain_models, "nexrad_pattern", g.nexrad_pattern, ...
                "el_step_deg", g.el_step_deg, "el_round_deg", g.el_round_deg, "el_pad_deg", g.el_pad_deg, ...
                "sync_types", L_.sync_types, "sync_off_axis_deg", [100 170], "sync_variant", "sync", ...
                "sync_check_type", "ASR-11", "sync_check_dbi", NaN, "separation_ceiling_mhz", 40, ...
                "in_kind", "made-up kind", "notes", "made-up note."}, varargin];
            s = retune_step2_cases_rev1([], L_.env, args{:});
        end
    end

    methods (Static)
        function T = read_csv(f)
            % Header on line 1 always (readtable's guess can take an
            % all-text first row for data).
            o = detectImportOptions(f, Delimiter=",", VariableNamingRule="preserve", TextType="string");
            o.VariableNamesLine = 1;
            o.DataLines = [2 Inf];
            T = readtable(f, o);
        end
    end

    methods (Test)
        function everyCaseFromOnePathLossRun(testCase)
            out = fullfile(testCase.tmp, "all");
            s = testCase.run_cases(out);
            testCase.verifyEqual(s, fullfile(out, "cases", "cases_summary.csv"));
            T = test_retune_step2_cases_rev1.read_csv(s);
            testCase.verifyEqual(T.case_id, ["base"; "hi"]);
            testCase.verifyEqual(T.link_budget_csv, [fullfile(out, "cases", "base", "link_budget_t_case_base_sync_cap40.csv")
                fullfile(out, "cases", "hi", "link_budget_t_case_hi_sync_cap40.csv")]);
            testCase.verifyTrue(all(isfile(T.link_budget_csv)));
            % One path loss table, a column per reliability (10 and 50 %).
            p = read_split_csv_rev1([], fullfile(out, "cases", "step2_pathloss_t_cases.csv"));
            fs = p.category == "free_space";
            testCase.verifyEqual(p.pathloss_db_r10(fs), p.pathloss_db_r50(fs));
            % Same path loss in both cases; NEXRAD-end gain at 99.9 % is at
            % least the 99 % value; ATC-ATC pairs (synchronized, no
            % percentile) are the same in both.
            eb = test_retune_step2_cases_rev1.read_csv(T.link_budget_csv(1));
            eh = test_retune_step2_cases_rev1.read_csv(T.link_budget_csv(2));
            testCase.verifyEqual(height(eb), 20);                                % every pair above 0 MHz in both
            [~, ih] = ismember([eb.tx_index, eb.rx_index], [eh.tx_index, eh.rx_index], "rows");
            eh = eh(ih, :);
            testCase.verifyEqual(eh.pathloss_db, eb.pathloss_db);
            fs = ~isnan(eb.pathloss_db);                                        % the 16 free-space pairs (colocated: no loss)
            nex = (eb.tx_radar_type == "WSR-88D" | eb.rx_radar_type == "WSR-88D") & fs;
            testCase.verifyEqual(nnz(nex), 8);
            testCase.verifyGreaterThanOrEqual(eh.mac_dbi(nex), eb.mac_dbi(nex));
            testCase.verifyGreaterThan(sum(eh.mac_dbi(nex)), sum(eb.mac_dbi(nex)));    % 99.9 % above 99 % somewhere
            atc = ~nex & fs;
            testCase.verifyEqual(eh.mac_dbi(atc), eb.mac_dbi(atc));
            % The case's I/N (0 dB here) reaches its in_parameters file.
            r = readtable(fullfile(out, "cases", "hi", "link_budget_t_case_hi_sync_cap40_in_parameters.csv"), TextType="string");
            testCase.verifyEqual(unique(r.in_db), 0);
        end

        function caseIdsPickCasesAndWarnOnStaleFolders(testCase)
            % Only "hi", reading the merged stage's path loss table (no path
            % loss run of its own); a leftover folder "old" is named in a
            % warning.
            out = fullfile(testCase.tmp, "one");
            pl = retune_step2_pathloss_rev1([], testCase.L.env, radar_csv=testCase.clean, config_dir=testCase.L.config_dir, ...
                states=strings(1, 0), dropped_margin_db=20, cache_dir=fullfile(testCase.tmp, "cache", "pieces"), ...
                out_folder=out, run_id="t", extra_reliabilities=[10 50]);
            mkdir(fullfile(out, "cases", "old"));
            testCase.verifyWarning(@() testCase.run_cases(out, case_ids="hi", pathloss_csv=pl), "retune:staleCaseFolder");
            T = test_retune_step2_cases_rev1.read_csv(fullfile(out, "cases", "cases_summary.csv"));
            testCase.verifyEqual(T.case_id, "hi");
            testCase.verifyFalse(isfolder(fullfile(out, "cases", "base")));
            testCase.verifyFalse(isfile(fullfile(out, "cases", "step2_pathloss_t_cases.csv")));   % no second path loss run
        end

        function unknownCaseIdStops(testCase)
            testCase.verifyError(@() testCase.run_cases(fullfile(testCase.tmp, "bad"), case_ids="nope"), ...
                "retune:linkBudgetCases");
        end
    end
end
