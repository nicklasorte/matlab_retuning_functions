classdef test_step2_cases_rev1 < matlab.unittest.TestCase
    %TEST_STEP2_CASES_REV1 Helpers for computing every link budget case
    %   (I/N, mutual antenna gain percentile, ITM reliability) from one
    %   step 2 run. Made-up values; expected results worked out by hand.

    properties
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = f.Folder;
        end
    end

    methods (Test)
        function readsCases(testCase)
            % Two cases; blank in_db means the pair inputs' value (NaN).
            f = fullfile(testCase.folder, "cases.csv");
            writelines(["case_id,itm_reliability_pct,mac_pct_nexrad_end,in_db,source"; ...
                "base,20,99,,today"; "in_m6,1,99.9,-6,sweep"], f);
            c = read_link_budget_cases_rev1([], f, -6);
            testCase.verifyEqual(c.case_id, ["base"; "in_m6"]);
            testCase.verifyEqual(c.itm_reliability_pct, [20; 1]);
            testCase.verifyEqual(c.mac_pct_nexrad_end, [99; 99.9]);
            testCase.verifyTrue(isnan(c.in_db(1)));
            testCase.verifyEqual(c.in_db(2), -6);
        end

        function casesStopOnBadValues(testCase)
            f = fullfile(testCase.folder, "cases.csv");
            bad = {"base,20,99,,a" + newline + "base,10,99,,b", ...   % id twice
                   "x,0,99,,a", ...                                  % reliability 0
                   "x,20,100,,a", ...                                % percentile 100
                   "x,20,99,-10,a", ...                              % below the -6 dB floor
                   "x y,20,99,,a"};                                  % id with a space
            for k = 1:numel(bad)
                writelines(["case_id,itm_reliability_pct,mac_pct_nexrad_end,in_db,source"; string(bad{k})], f);
                testCase.verifyError(@() read_link_budget_cases_rev1([], f, -6), "retune:linkBudgetCases");
            end
        end

        function caseTableRedoesPromotion(testCase)
            % Red team RT-01 (2026-12-16). Four dropped-check pairs outside
            % the screen, required path loss 150 dB; base column (20 %)
            % and case column (10 %):
            %   pair 1: 149 / 151  promoted in the base run, not in the case
            %   pair 2: 150.5 / 149 not promoted in the base, promoted in the case
            %   pair 3: 140 / 140  promoted in both
            %   pair 4: inside the screen (within_se 1, not promoted), 160 / 160
            % By hand, for the 10 % case: within_se [0 1 1 1],
            % screen_promoted [0 1 1 0], pathloss_db [151 149 140 160], and
            % the reliability columns are gone.
            here = fileparts(mfilename("fullpath"));
            lb = fullfile(here, "..", "external", "matlab_retuning_linkbudget", "src");
            testCase.assumeTrue(isfolder(lb), "matlab_retuning_linkbudget not in external/");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(lb));
            t = table([1; 2; 3; 4], [2; 3; 4; 1], [1; 0; 1; 1], [true; true; true; false], [150; 150; 150; 150], ...
                [149; 150.5; 140; 160], [149; 150.5; 140; 160], [151; 149; 140; 160], [true; false; true; false], ...
                VariableNames=["tx", "rx", "within_se", "dropped_check", "rpl_db", "pathloss_db", "pathloss_db_r20", "pathloss_db_r10", "screen_promoted"]);
            out = case_pathloss_table_rev1([], t, 10);
            testCase.verifyEqual(double(out.within_se), [0; 1; 1; 1]);
            testCase.verifyEqual(logical(out.screen_promoted), [false; true; true; false]);
            testCase.verifyEqual(out.pathloss_db, [151; 149; 140; 160]);
            testCase.verifyFalse(any(startsWith(string(out.Properties.VariableNames), "pathloss_db_r")));
            % The base case gives the base run's table back (same promotions).
            base = case_pathloss_table_rev1([], t, 20);
            testCase.verifyEqual(double(base.within_se), [1; 0; 1; 1]);
            testCase.verifyEqual(logical(base.screen_promoted), [true; false; true; false]);
            testCase.verifyError(@() case_pathloss_table_rev1([], t, 5), "retune:linkBudgetCases");
        end

        function reliabilityColumnNames(testCase)
            % Red team RT-05. Names round-trip exactly; collisions,
            % rounding, and names that aren't valid variable names stop.
            n = rel_column_names_rev1([20 10 5 1 50 0.5]);
            testCase.verifyEqual(n, ["pathloss_db_r20", "pathloss_db_r10", "pathloss_db_r5", "pathloss_db_r1", "pathloss_db_r50", "pathloss_db_r0_5"]);
            testCase.verifyError(@() rel_column_names_rev1([20 20.00000000001]), "retune:linkBudgetCases");
            testCase.verifyError(@() rel_column_names_rev1(99.999999999), "retune:linkBudgetCases");
            testCase.verifyError(@() rel_column_names_rev1(1e-5), "retune:linkBudgetCases");
        end

        function casesStopOnBadInDb(testCase)
            % Red team RT-02. Only an empty in_db cell means "keep the pair
            % inputs"; text, a Unicode minus, Inf, and NaN stop.
            f = fullfile(testCase.folder, "cases.csv");
            for v = ["6 dB", string(char(8722)) + "6", "Inf", "NaN", "-Inf"]
                writelines(["case_id,itm_reliability_pct,mac_pct_nexrad_end,in_db,source"; "x,20,99," + v + ",a"], f, Encoding="UTF-8");
                testCase.verifyError(@() read_link_budget_cases_rev1([], f, -6), "retune:linkBudgetCases", "in_db " + v);
            end
        end

        function caseIdsUniqueIgnoringCase(testCase)
            % Red team RT-04. "Base" and "base" share a folder on macOS and
            % Windows; reserved Windows names can't be folders.
            f = fullfile(testCase.folder, "cases.csv");
            for rows = {["Base,20,99,,a"; "base,10,99,,b"], "CON,20,99,,a", "nul,20,99,,a", "COM1,20,99,,a"}
                writelines(["case_id,itm_reliability_pct,mac_pct_nexrad_end,in_db,source"; rows{1}], f);
                testCase.verifyError(@() read_link_budget_cases_rev1([], f, -6), "retune:linkBudgetCases", strjoin(rows{1}, " | "));
            end
        end

        function twoLevelRejectsCaseInDb(testCase)
            % Red team RT-07. With in_mode two_level the link budget reads
            % in_on_tune_db and in_off_tune_db, so a case in_db would change
            % the screen only; that stops. A blank case in_db still runs.
            src = fullfile(testCase.folder, "cfg"); mkdir(src);
            writelines(["tx_type,rx_type,mac_percentile_pct,in_db,in_kind,source,verify_flag"; ...
                "ASR-9,ASR-9,99.99,10,single-entry,s,v"], fullfile(src, "pair_inputs_rev1.csv"));
            writelines(["setting,value,unit,source"; "itm_reliability_pct,20,percent,s"; "in_mode,two_level,,s"], ...
                fullfile(src, "run_settings_rev1.csv"));
            c = table("in_m6", 20, 99, -6, VariableNames=["case_id", "itm_reliability_pct", "mac_pct_nexrad_end", "in_db"]);
            testCase.verifyError(@() write_case_config_rev1([], src, fullfile(testCase.folder, "o1"), c), "retune:linkBudgetCases");
            c.in_db = NaN;
            write_case_config_rev1([], src, fullfile(testCase.folder, "o2"), c);
            testCase.verifyTrue(isfile(fullfile(testCase.folder, "o2", "pair_inputs_rev1.csv")));
        end

        function caseConfigKeepsFullPrecision(testCase)
            % Red team RT-05: 99.999999999 must not be written as 100.
            src = fullfile(testCase.folder, "cfg"); mkdir(src);
            writelines(["tx_type,rx_type,mac_percentile_pct,in_db,in_kind,source,verify_flag"; ...
                "ASR-9,WSR-88D,99,10,single-entry,s,v"], fullfile(src, "pair_inputs_rev1.csv"));
            writelines(["setting,value,unit,source"; "itm_reliability_pct,20,percent,s"], fullfile(src, "run_settings_rev1.csv"));
            c = table("p", 20, 99.999999999, NaN, VariableNames=["case_id", "itm_reliability_pct", "mac_pct_nexrad_end", "in_db"]);
            out = fullfile(testCase.folder, "o3");
            write_case_config_rev1([], src, out, c);
            p = readtable(fullfile(out, "pair_inputs_rev1.csv"), TextType="string");
            testCase.verifyEqual(p.mac_percentile_pct, 99.999999999);
        end

        function screensCombine(testCase)
            % Pair 1 inside only screen B, pair 2 inside A only, pair 3 in
            % neither. within_se is the union; rpl_db the larger (more
            % demanding); se_loss_db the smaller; se_limit_km the larger
            % (NaN outside). A: rpl [100 120 90], se [110 115 130],
            % limit [NaN 40 NaN]. B: rpl [116 118 95], se [108 125 131],
            % limit [30 NaN NaN]. Expected within [1 1 0], rpl [116 120 95],
            % se [108 115 130], limit [30 40 NaN].
            base = table([1; 2; 3], [2; 3; 1], VariableNames=["tx", "rx"]);
            A = base; A.rpl_db = [100; 120; 90]; A.se_loss_db = [110; 115; 130]; A.within_se = [0; 1; 0]; A.se_limit_km = [NaN; 40; NaN];
            B = base; B.rpl_db = [116; 118; 95]; B.se_loss_db = [108; 125; 131]; B.within_se = [1; 0; 0]; B.se_limit_km = [30; NaN; NaN];
            s = combine_screens_rev1([], {A, B});
            testCase.verifyEqual(logical(s.within_se), [true; true; false]);
            testCase.verifyEqual(s.rpl_db, [116; 120; 95]);
            testCase.verifyEqual(s.se_loss_db, [108; 115; 130]);
            testCase.verifyEqual(s.se_limit_km, [30; 40; NaN]);
        end

        function screensMustAlign(testCase)
            A = table([1; 2], [2; 1], [1; 1], [1; 1], [0; 1], [NaN; 5], VariableNames=["tx", "rx", "rpl_db", "se_loss_db", "within_se", "se_limit_km"]);
            B = A([2 1], :);
            testCase.verifyError(@() combine_screens_rev1([], {A, B}), "retune:linkBudgetCases");
        end

        function caseConfigChangesOnlyCaseValues(testCase)
            % pair_inputs: ASR-9 -> WSR-88D and WSR-88D -> WSR-88D get the
            % case percentile 99.9; ASR-9 -> ASR-9 keeps 99.99. Every pair
            % gets in_db -6. run_settings: itm_reliability_pct 1. Other
            % files are copied byte for byte.
            src = fullfile(testCase.folder, "cfg"); mkdir(src);
            writelines(["tx_type,rx_type,mac_percentile_pct,in_db,in_kind,source,verify_flag"; ...
                "ASR-9,ASR-9,99.99,10,single-entry,s,v"; "ASR-9,WSR-88D,99,10,single-entry,s,v"; ...
                "WSR-88D,WSR-88D,99,10,single-entry,s,v"], fullfile(src, "pair_inputs_rev1.csv"));
            writelines(["setting,value,unit,source"; "itm_reliability_pct,20,percent,s"; "fdr_step_mhz,1,MHz,s"], ...
                fullfile(src, "run_settings_rev1.csv"));
            writelines(["a,b"; "007,08081e4"], fullfile(src, "radar_systems_rev1.csv"));
            c = table("in_m6", 1, 99.9, -6, VariableNames=["case_id", "itm_reliability_pct", "mac_pct_nexrad_end", "in_db"]);
            out = fullfile(testCase.folder, "case_cfg");
            write_case_config_rev1([], src, out, c);
            p = readtable(fullfile(out, "pair_inputs_rev1.csv"), TextType="string");
            testCase.verifyEqual(p.mac_percentile_pct, [99.99; 99.9; 99.9]);
            testCase.verifyEqual(p.in_db, [-6; -6; -6]);
            r = readtable(fullfile(out, "run_settings_rev1.csv"), TextType="string", Delimiter=",");
            testCase.verifyEqual(string(r.value(r.setting == "itm_reliability_pct")), "1");
            testCase.verifyEqual(string(r.value(r.setting == "fdr_step_mhz")), "1");
            testCase.verifyEqual(fileread(fullfile(out, "radar_systems_rev1.csv")), fileread(fullfile(src, "radar_systems_rev1.csv")));
        end

        function blankInDbKeepsPairInputs(testCase)
            src = fullfile(testCase.folder, "cfg"); mkdir(src);
            writelines(["tx_type,rx_type,mac_percentile_pct,in_db,in_kind,source,verify_flag"; ...
                "ASR-9,WSR-88D,99,10,single-entry,s,v"; "ASR-9,ASR-9,99.99,6,single-entry,s,v"], fullfile(src, "pair_inputs_rev1.csv"));
            writelines(["setting,value,unit,source"; "itm_reliability_pct,20,percent,s"], fullfile(src, "run_settings_rev1.csv"));
            c = table("base", 20, 99, NaN, VariableNames=["case_id", "itm_reliability_pct", "mac_pct_nexrad_end", "in_db"]);
            out = fullfile(testCase.folder, "case_cfg");
            write_case_config_rev1([], src, out, c);
            p = readtable(fullfile(out, "pair_inputs_rev1.csv"), TextType="string");
            testCase.verifyEqual(p.in_db, [10; 6]);
        end
    end
end
