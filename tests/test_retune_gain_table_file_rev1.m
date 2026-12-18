classdef test_retune_gain_table_file_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_GAIN_TABLE_FILE_REV1 Cache file name of a gain table: the
    %   radar type (lower case, no hyphen) plus 12 characters of a hash of
    %   every input. Made-up commit, types, and grids.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            % stage_hash_rev1 comes from matlab_retuning_linkbudget.
            lb = fullfile(here, "..", "external", "matlab_retuning_linkbudget", "src");
            if ~isfolder(lb)
                lb = fullfile(here, "..", "..", "matlab_retuning_linkbudget", "src");
            end
            testCase.fatalAssertTrue(isfolder(lb), "matlab_retuning_linkbudget not in external/ or beside this repo");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(lb));
        end
    end

    methods (Test)
        function nameHasTypeAndHash(testCase)
            % "WSR-88D" -> "wsr88d"; folder kept; 12 hex characters; .mat.
            f = retune_gain_table_file_rev1("cachedir", "abc1234", "WSR-88D", "pat1", -1:0.5:1);
            [folder, name, ext] = fileparts(f);
            testCase.verifyEqual(string(folder), "cachedir");
            testCase.verifyEqual(string(ext), ".mat");
            testCase.verifyTrue(startsWith(name, "gain_table_wsr88d_"));                 % by hand
            testCase.verifyEqual(strlength(name), strlength("gain_table_wsr88d_") + 12);   % 12 hash characters
            testCase.verifyNotEmpty(regexp(name, "_[0-9a-f]{12}$", "once"));
        end

        function sameInputsSameNameAnyChangeNewName(testCase)
            a = retune_gain_table_file_rev1("c", "abc1234", "ASR-11", "pat1", -1:0.5:1);
            testCase.verifyEqual(retune_gain_table_file_rev1("c", "abc1234", "ASR-11", "pat1", -1:0.5:1), a);   % deterministic
            testCase.verifyTrue(contains(a, "gain_table_asr11_"));
            % Each input is in the hash: another commit, pattern, or grid
            % gives another file; the type part changes with the type.
            others = [retune_gain_table_file_rev1("c", "abc1235", "ASR-11", "pat1", -1:0.5:1)
                retune_gain_table_file_rev1("c", "abc1234", "ASR-11", "pat2", -1:0.5:1)
                retune_gain_table_file_rev1("c", "abc1234", "ASR-11", "pat1", -1:0.25:1)];
            testCase.verifyFalse(any(others == a));
            testCase.verifyEqual(numel(unique(others)), 3);
        end

        function gridMustBeARow(testCase)
            % el_grid_deg is (1, :): a 2-by-2 grid is rejected.
            testCase.verifyError(@() retune_gain_table_file_rev1("c", "x", "T", "p", [1 2; 3 4]), ...
                "MATLAB:validation:IncompatibleSize");
        end
    end
end
