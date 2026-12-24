classdef test_check_scenarios_rev1 < matlab.unittest.TestCase
    %TEST_CHECK_SCENARIOS_REV1 Scenarios that can't be solved stop before step 1.
    %   The margin cases it returns, by hand: a scenario needs a case only
    %   when its margin (its own, or the sheet's when blank) is above 0, and
    %   it is its own case, or the sheet's when blank.

    properties
        base
        scen
        ids = ["base"; "m6"; "m10"]
        purpose = ["criterion"; "criterion"; "screen"]
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function inputs(testCase)
            b = ["margin_mhz", "0"; "margin_case", "m10"; "single_freq_atc", "true"; "release_first", "true"
                "atc_family", "F"; "nexrad_family", "W"; "keep_rule", "lowest_in_band"; "keep_band_mhz", "1-2"; "move_all_atc", "false"
                "add_nexrad_band_mhz", "1-2"; "core_band_mhz", "1-2"; "waterfall", "false"; "waterfall_band_mhz", "1-2"; "atc_band_mhz", "1-2"
                "nexrad_band_mhz", "1-2"; "avoid_below_mhz", "1"; "bonus_at_mhz", "1"; "w_core", "1"; "w_bonus", "1"; "w_below", "1"
                "hybrid", "false"; "w_core_hybrid", "1"; "w_keep_hybrid", "1"; "step_order", "none"; "must_move_optional", "false"
                "goal2", "none"; "nexrad_soft_top_mhz", "1"; "w2_atc_guard", "1"; "w2_nexrad_above", "1"; "w2_nexrad_mhz_above", "1"
                "mode", "any"; "seconds", "1"; "workers", "1"; "max_rounds", "1"];
            testCase.base = table(b(:, 1), b(:, 2), repmat("made up", size(b, 1), 1), VariableNames=["setting", "value", "source"]);
            % S2 comes before its looser neighbor S1.
            testCase.scen = table(["S2"; "S1"], ["S1"; missing], string([missing; missing]), string([missing; missing]), string([missing; missing]), ...
                VariableNames=["scenario", "looser", "lb_case", "margin_mhz", "margin_case"]);
        end
    end

    methods
        function m = check(testCase)
            m = check_scenarios_rev1([], testCase.scen, testCase.base, testCase.ids, testCase.purpose, false);
        end
        function stops(testCase, words)
            msg = "";
            try testCase.check(); catch e, msg = string(e.message); end
            testCase.verifySubstring(msg, words);
        end
        function margins(testCase, sheet, mhz, own, expected)
            testCase.base.value(1) = sheet;
            testCase.scen.margin_mhz = mhz;
            testCase.scen.margin_case = own;
            testCase.verifyEqual(testCase.check(), expected);
        end
    end

    methods (Test)
        function margin_cases_by_hand(testCase)
            none = strings(0, 1); no = string(missing);
            testCase.margins("0", [no; no], [no; no], none);
            testCase.margins("0", ["1"; no], [no; "m6"], "m10");           % S1 has a case and no margin
            testCase.margins("0", ["1"; "1"], [no; "m6"], ["m10"; "m6"]);
            testCase.margins("0", ["1"; "0"], ["m6"; no], "m6");
            testCase.margins("1", [no; no], [no; "m6"], ["m10"; "m6"]);    % the sheet's margin
            testCase.margins("1", ["0"; no], [no; "m6"], "m6");            % S2 turns it off
        end

        function bad_margins_stop(testCase)
            testCase.scen.margin_mhz = ["-1"; missing]; testCase.stops("margin_mhz");
            testCase.scen.margin_mhz = ["one"; missing]; testCase.stops("margin_mhz");
            testCase.scen.margin_mhz = ["1"; missing];
            testCase.scen.margin_case = ["m7"; missing]; testCase.stops("m7");
            testCase.scen.margin_case = string([missing; missing]);
            testCase.base(testCase.base.setting == "margin_case", :) = []; testCase.stops("margin_case");
            testCase.base = [testCase.base; {"margin_case", "m10", ""}];
            testCase.ids = strings(0, 1); testCase.purpose = strings(0, 1); testCase.stops("m10");
        end

        function other_settings_stop(testCase)
            s = testCase.scen;
            testCase.scen.lb_case = ["m10"; missing]; testCase.stops("lb_case m10"); testCase.scen = s;      % a screen case
            testCase.scen.lb_case = ["m7"; missing]; testCase.stops("lb_case m7"); testCase.scen = s;
            testCase.scen.first_goal = ["on"; missing]; testCase.stops("first_goal"); testCase.scen = s;
            testCase.scen.channel_limits = ["on"; missing]; testCase.scen.limits_floor_mhz = ["1"; missing]; testCase.stops("channel_limits"); testCase.scen = s;
            testCase.scen.ceiling_mhz = ["0"; missing]; testCase.stops("ceiling_mhz"); testCase.scen = s;
            testCase.scen.margn_mhz = ["1"; missing]; testCase.stops("margn_mhz"); testCase.scen = s;
            testCase.scen.looser(2) = "S2"; testCase.stops("cycle"); testCase.scen = s;
            testCase.scen.looser(1) = "S9"; testCase.stops("S9"); testCase.scen = s;
            testCase.scen.scenario(2) = "S2"; testCase.stops("unique"); testCase.scen = s;
            testCase.scen.lb_case = ["m6"; missing];
            testCase.verifyEqual(testCase.check(), strings(0, 1));
        end
    end
end
