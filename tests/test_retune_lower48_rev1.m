classdef test_retune_lower48_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_LOWER48_REV1 The 48 contiguous states and DC.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function fortyEightStatesAndDc(testCase)
            s = retune_lower48_rev1();
            testCase.verifySize(s, [1 49]);                 % 48 states + DC
            testCase.verifyEqual(numel(unique(s)), 49);     % no code twice
            testCase.verifyTrue(all(strlength(s) == 2));    % two-letter codes
            testCase.verifyTrue(all(ismember(["DC", "ME", "FL", "WA", "CA", "TX", "WY"], s)));
        end

        function noAlaskaHawaiiOrTerritories(testCase)
            s = retune_lower48_rev1();
            testCase.verifyFalse(any(ismember(["AK", "HI", "PR", "VI", "GU", "MP", "AS"], s)));
        end
    end
end
