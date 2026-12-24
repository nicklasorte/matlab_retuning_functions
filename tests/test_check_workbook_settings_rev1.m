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
            testCase.base = table(["separation"; "calculated_ceiling_mhz"; "gmf_cap"; "gmf_cap_from_mhz"; "single_freq_atc"; "release_first"; "margin_mhz"; "margin_case"], ...
                ["calculated"; "100"; "radar"; "100"; "true"; "true"; "0"; "m6"], VariableNames=["setting", "value"]);
            testCase.scen = table(["S1"; "S2"], ["x"; "y"], [missing; "1"], ["100.0"; missing], VariableNames=["scenario", "label", "margin_mhz", "gmf_cap_from_mhz"]);
            testCase.cases = table(["m6"; "m10"], ["-6"; "-10"], VariableNames=["case_id", "in_db"]);
        end
    end

    methods
        function check_all(testCase)
            check_workbook_settings_rev1([], testCase.ps, testCase.base, testCase.scen, testCase.cases);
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

        function margin_level_and_size(testCase)
            testCase.set_base("margin_case", "m10"); testCase.stops();       % S2's margin is at -10 dB, the screen at -6
            testCase.set_base("margin_case", "m6");
            testCase.ps.workbook_margin_mhz = 2; testCase.stops();
        end

        function sheets_and_groups(testCase)
            p = testCase.ps;
            testCase.ps.workbook_sheets(2) = "a/b"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_sheets(2) = "base"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_sheets(2) = "Link budget"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_groups(1, 1) = "F"; testCase.stops(); testCase.ps = p;
            testCase.ps.workbook_page_header = string(repmat('x', 1, 251)); testCase.stops();
        end
    end
end
