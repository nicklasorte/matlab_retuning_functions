classdef test_retune_rev_folder_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_REV_FOLDER_REV1 A rev folder names its run: rev<N> holds
    %   gmf_rev<N>.xlsx and inputs_rev<N>.xlsx, and everything the run
    %   writes goes inside it: outputs, caches (retune_cache), and code
    %   (external).

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Static)
        function d = make(parent, name, files)
            d = fullfile(parent, name);
            mkdir(d);
            for f = files
                writelines("x", fullfile(d, f));
            end
        end
    end

    methods (Test)
        function findsBothFiles(testCase)
            tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            d = testCase.make(tmp, "rev7", ["gmf_rev7.xlsx", "inputs_rev7.xlsx"]);
            r = retune_rev_folder_rev1(d);
            testCase.verifyEqual(r.rev, 7);
            testCase.verifyEqual(r.gmf_xlsx, fullfile(d, "gmf_rev7.xlsx"));
            testCase.verifyEqual(r.inputs_xlsx, fullfile(d, "inputs_rev7.xlsx"));
            testCase.verifyEqual(r.rev_dir, d);
            testCase.verifyEqual(r.work_root, d);
            testCase.verifyEqual(r.cache_dir, fullfile(d, "retune_cache"));
        end

        function capitalRevAndTrailingSeparator(testCase)
            % Rev12 works too; a trailing separator is ignored.
            tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            d = testCase.make(tmp, "Rev12", ["gmf_rev12.xlsx", "inputs_rev12.xlsx"]);
            r = retune_rev_folder_rev1(d + filesep);
            testCase.verifyEqual(r.rev, 12);
            testCase.verifyEqual(r.rev_dir, d);
        end

        function missingFileNamesWhatIsExpected(testCase)
            tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            d = testCase.make(tmp, "rev3", "gmf_rev3.xlsx");
            testCase.verifyError(@() retune_rev_folder_rev1(d), "retune:revFolder");
            d2 = testCase.make(tmp, "rev4", ["gmf_rev3.xlsx", "inputs_rev3.xlsx"]);    % files of another rev
            testCase.verifyError(@() retune_rev_folder_rev1(d2), "retune:revFolder");
        end

        function folderMustBeNamedRev(testCase)
            tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            d = testCase.make(tmp, "run_seven", ["gmf_rev7.xlsx", "inputs_rev7.xlsx"]);
            testCase.verifyError(@() retune_rev_folder_rev1(d), "retune:revFolder");
            testCase.verifyError(@() retune_rev_folder_rev1(fullfile(tmp, "rev9")), "retune:revFolder");   % no such folder
        end
    end
end
