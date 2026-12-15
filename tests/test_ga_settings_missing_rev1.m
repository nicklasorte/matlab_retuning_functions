classdef test_ga_settings_missing_rev1 < matlab.unittest.TestCase
    %TEST_GA_SETTINGS_MISSING_REV1 Every setting the step 3 loader reads is
    %   checked before a run starts, so an old inputs workbook stops at the
    %   start, not after the path loss. Made-up phases p1 and p2.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function s = full_settings()
            per = ["move_family", "from_lo_mhz", "from_hi_mhz", "to_lo_mhz", "to_hi_mhz", ...
                "search_order", "optional_from_hi_mhz", "avoid_below_mhz"];
            glob = ["raster_mhz", "move_whole_radar", "pop_size", "max_pop_size", "max_iter", ...
                "max_num_no_change", "max_generations_factor"];
            names = ["p1_" + per, "p2_" + per, glob]';
            s = table(names, repmat("1", numel(names), 1), VariableNames=["setting", "value"]);
        end
    end

    methods (Test)
        function completeSettingsMissNothing(testCase)
            % 8 per-phase names x 2 phases + 7 shared names, all present -> none missing.
            missing = ga_settings_missing_rev1(testCase.full_settings(), ["p1", "p2"]);
            testCase.verifyEmpty(missing);
        end

        function oldWorkbookListsEveryMissingName(testCase)
            % An inputs workbook from before search order and optional movers:
            % drop those three names for both phases -> 6 names, phase order.
            s = testCase.full_settings();
            old = endsWith(s.setting, ["_search_order", "_optional_from_hi_mhz", "_avoid_below_mhz"]);
            missing = ga_settings_missing_rev1(s(~old, :), ["p1", "p2"]);
            testCase.verifyEqual(missing, ["p1_search_order"; "p1_optional_from_hi_mhz"; "p1_avoid_below_mhz"
                "p2_search_order"; "p2_optional_from_hi_mhz"; "p2_avoid_below_mhz"]);
        end

        function sharedNameMissing(testCase)
            % Only raster_mhz removed -> exactly that name.
            s = testCase.full_settings();
            missing = ga_settings_missing_rev1(s(s.setting ~= "raster_mhz", :), "p1");
            testCase.verifyEqual(missing, "raster_mhz");
        end

        function unusedPhaseIsNotChecked(testCase)
            % p2 rows removed, only p1 asked for -> nothing missing.
            s = testCase.full_settings();
            missing = ga_settings_missing_rev1(s(~startsWith(s.setting, "p2_"), :), "p1");
            testCase.verifyEmpty(missing);
        end
    end
end
