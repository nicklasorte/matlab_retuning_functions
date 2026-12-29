classdef test_check_workbook_settings_rev1 < matlab.unittest.TestCase
    %TEST_CHECK_WORKBOOK_SETTINGS_REV1 Workbook settings that can't work stop before step 1.
    %   Base rule: calculated separation, 100 MHz ceiling, radar cap from
    %   100 MHz. Scenario S1 changes nothing in the rule, S2 has a 1 MHz
    %   margin whose case m6 is at -6 dB.

    properties
        ps
        base
        scen
        cases
        config
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function inputs(testCase)
            testCase.ps = struct(step3_engine="cpsat", stop_after_step=3, run_scenarios=true, workbook_sheets=["Base"; "One"; "Two"], ...
                workbook_plans=["final"; "S1"; "S2"], workbook_screen_in_db=-6, workbook_margin_mhz=1, workbook_groups=["F/A", "First"; "F/*", "Rest"], ...
                workbook_page_header="MADE UP");
            % Every setting read_cpsat_settings_rev1 requires, made up.
            b = ["separation", "calculated"; "calculated_ceiling_mhz", "100"; "gmf_cap", "radar"; "gmf_cap_from_mhz", "100"
                "single_freq_atc", "true"; "release_first", "true"; "margin_mhz", "0"; "margin_case", "m6"
                "atc_family", "F"; "nexrad_family", "W"; "keep_rule", "lowest_in_band"; "keep_band_mhz", "1-2"; "move_all_atc", "false"
                "add_nexrad_band_mhz", "1-2"; "core_band_mhz", "1-2"; "waterfall", "false"; "waterfall_band_mhz", "1-2"; "atc_band_mhz", "1-2"
                "nexrad_band_mhz", "1-2"; "avoid_below_mhz", "1"; "bonus_at_mhz", "1"; "w_core", "1"; "w_bonus", "1"; "w_below", "1"
                "hybrid", "false"; "w_core_hybrid", "1"; "w_keep_hybrid", "1"; "step_order", "none"; "must_move_optional", "false"
                "goal2", "none"; "nexrad_soft_top_mhz", "1"; "w2_atc_guard", "1"; "w2_nexrad_above", "1"; "w2_nexrad_mhz_above", "1"
                "mode", "any"; "seconds", "1"; "workers", "1"; "max_rounds", "1"];
            % A sheet also has a source column, and a scenario can set what the
            % sheet doesn't have (two_freq_agencies).
            testCase.base = table(b(:, 1), b(:, 2), repmat("made up", size(b, 1), 1), VariableNames=["setting", "value", "source"]);
            testCase.scen = table(["S1"; "S2"], ["x"; "y"], [missing; "1"], ["100.0"; missing], ["X"; missing], ...
                VariableNames=["scenario", "label", "margin_mhz", "gmf_cap_from_mhz", "two_freq_agencies"]);
            testCase.cases = table(["m6"; "m10"; "rel"; "pct"], ["-6"; "-10"; "-6"; "-6"], ["20"; "20"; "1"; "20"], ["99"; "99"; "99"; "99.9"], ...
                VariableNames=["case_id", "in_db", "itm_reliability_pct", "mac_pct_nexrad_end"]);
            % The base link budget: 20 percent, 99 percent with a WSR-88D, +10 dB.
            testCase.config = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            writelines(["setting,value"; "itm_reliability_pct,20"], fullfile(testCase.config, "run_settings_rev1.csv"));
            writelines(["tx_type,rx_type,mac_percentile_pct,in_db"; "ASR,ASR,99.99,10"; "ASR,WSR-88D,99,10"; "WSR-88D,ASR,99,10"; "WSR-88D,WSR-88D,99,10"], ...
                fullfile(testCase.config, "pair_inputs_rev1.csv"));
        end
    end

    methods
        function check_all(testCase)
            check_workbook_settings_rev1([], testCase.ps, testCase.base, testCase.scen, testCase.cases, testCase.config);
        end
        function stops(testCase)
            testCase.verifyError(@() testCase.check_all(), "retune:inputsWorkbook");
        end
        function set_base(testCase, name, v)
            testCase.base.value(testCase.base.setting == name) = v;
        end
    end

    methods (Test)
        function good_settings_pass(testCase)
            testCase.verifyWarningFree(@() testCase.check_all());
        end

        function off_needs_nothing(testCase)
            testCase.ps.workbook_plans = strings(0, 1);
            testCase.ps.step3_engine = "exact";
            testCase.verifyWarningFree(@() testCase.check_all());
        end

        function run_settings(testCase)
            p = testCase.ps;
            testCase.ps.step3_engine = "exact"; testCase.stops(); testCase.ps = p;
            testCase.ps.stop_after_step = 2; testCase.stops(); testCase.ps = p;
            testCase.ps.run_scenarios = false; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_plans(2) = "S9"; testCase.stops();
        end

        function base_rule(testCase)
            b = testCase.base;
            testCase.set_base("separation", "required"); testCase.stops(); testCase.base = b;
            testCase.set_base("gmf_cap", "radar_kept"); testCase.stops(); testCase.base = b;
            testCase.set_base("release_first", "false"); testCase.stops();
        end

        function scenario_with_its_own_rule(testCase)
            s = testCase.scen;
            testCase.scen.gmf_cap = ["record"; missing]; testCase.stops(); testCase.scen = s;
            testCase.scen.lb_case = [missing; "m6"]; testCase.stops(); testCase.scen = s;
            testCase.scen.ceiling_mhz = ["80"; missing]; testCase.stops(); testCase.scen = s;
            testCase.scen.add_mhz = ["2"; missing]; testCase.stops();
            testCase.scen.add_mhz = ["0"; missing]; testCase.verifyWarningFree(@() testCase.check_all());
        end

        function scenario_with_its_own_listed_pairs(testCase)
            testCase.scen.todays_separation_pairs = ["A 1|B 1"; missing];
            testCase.stops();
            testCase.base = [testCase.base; table("todays_separation_pairs", "A 1|B 1", "made up", VariableNames=testCase.base.Properties.VariableNames)];
            testCase.check_all();      % the same pairs as the base: fine
        end

        function margin_level_and_size(testCase)
            testCase.set_base("margin_case", "m10"); testCase.stops();       % S2's margin is at -10 dB, the screen at -6
            testCase.set_base("margin_case", "m6");
            testCase.ps.workbook_margin_mhz = 2; testCase.stops();
        end

        function margin_from_another_link_budget(testCase)
            testCase.set_base("margin_case", "rel"); testCase.stops();       % 1 percent, not 20
            testCase.set_base("margin_case", "pct"); testCase.stops();       % 99.9 percent, not 99
            % One pair with a WSR-88D end at another percentile is enough.
            testCase.set_base("margin_case", "m6");
            f = fullfile(testCase.config, "pair_inputs_rev1.csv");
            writelines(replace(readlines(f, EmptyLineRule="skip"), "ASR,WSR-88D,99,", "ASR,WSR-88D,98,"), f);
            testCase.stops();
        end

        function screen_above_the_criterion(testCase)
            % At 11 dB, pairs between 10 and 11 dB have a separation and no row.
            testCase.ps.workbook_plans = "final"; testCase.ps.workbook_sheets = "Base";
            testCase.ps.workbook_screen_in_db = 11; testCase.stops();
            % The lowest criterion counts: with one pair at 3 dB, 5 dB is too high.
            f = fullfile(testCase.config, "pair_inputs_rev1.csv");
            old = readlines(f, EmptyLineRule="skip");
            writelines(replace(old, "ASR,ASR,99.99,10", "ASR,ASR,99.99,3"), f);
            testCase.ps.workbook_screen_in_db = 5; testCase.stops();
            writelines(old, f);
            testCase.ps.workbook_screen_in_db = 10;
            testCase.verifyWarningFree(@() testCase.check_all());
        end

        function values_read_as_the_solver_reads_them(testCase)
            b = testCase.base;
            testCase.set_base("release_first", "1"); testCase.set_base("separation", "Calculated");
            testCase.verifyWarningFree(@() testCase.check_all());
            testCase.set_base("release_first", "0"); testCase.set_base("single_freq_atc", "1"); testCase.stops();
            % No gmf_cap rows: record, every row. A scenario may say so.
            testCase.base = b(~ismember(b.setting, ["gmf_cap", "gmf_cap_from_mhz"]), :);
            testCase.scen.gmf_cap = ["record"; missing];
            testCase.scen.gmf_cap_from_mhz = ["none"; missing];
            testCase.verifyWarningFree(@() testCase.check_all());
        end

        function sheets_and_groups(testCase)
            p = testCase.ps;
            testCase.ps.workbook_sheets(2) = "a/b"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_sheets(2) = "base"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_sheets(2) = "Link budget"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_groups(1, 1) = "F"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_page_header = string(repmat('x', 1, 251)); testCase.stops();
            testCase.ps.workbook_page_header = string(repmat('&', 1, 126)); testCase.stops();     % written as 252
            testCase.ps.workbook_page_header = string(repmat('&', 1, 125)); testCase.verifyWarningFree(@() testCase.check_all());
            for s = ["'Base", "Base'", "History", "history", string(repmat('n', 1, 32)), ""]
                testCase.ps.workbook_sheets(2) = s; testCase.stops();
            end
            testCase.ps.workbook_sheets(2) = string(repmat('n', 1, 31)); testCase.verifyWarningFree(@() testCase.check_all());
        end
    end
end
