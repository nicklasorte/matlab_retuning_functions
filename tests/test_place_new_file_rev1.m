classdef test_place_new_file_rev1 < matlab.unittest.TestCase
    %TEST_PLACE_NEW_FILE_REV1 A finished temporary file becomes the final
    %   file only if no file is there yet; drives without hard links (some
    %   Windows and network drives) fall back to a rename.

    properties
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            testCase.folder = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function f = write(testCase, name, text)
            f = fullfile(testCase.folder, name);
            writelines(text, f);
        end
    end

    methods (Test)
        function placesANewFile(testCase)
            % Hard links work here -> final file holds "plan".
            tmp = testCase.write("t1.csv", "plan");
            f = fullfile(testCase.folder, "plan.csv");
            place_new_file_rev1(tmp, f);
            testCase.verifyEqual(readlines(f, EmptyLineRule="skip"), "plan");
        end

        function existingFileIsKept(testCase)
            % A file already there: error retune:placeFile, and it still holds "first".
            f = testCase.write("plan.csv", "first");
            tmp = testCase.write("t2.csv", "second");
            testCase.verifyError(@() place_new_file_rev1(tmp, f), "retune:placeFile");
            testCase.verifyEqual(readlines(f, EmptyLineRule="skip"), "first");
        end

        function driveWithoutHardLinksFallsBackToRename(testCase)
            % The link call fails as on the P: drive -> the rename puts "plan" in place.
            tmp = testCase.write("t3.csv", "plan");
            f = fullfile(testCase.folder, "plan.csv");
            no_links = @(~, ~) error("test:noLinks", "The parameter is incorrect");
            place_new_file_rev1(tmp, f, link_fn=no_links);
            testCase.verifyEqual(readlines(f, EmptyLineRule="skip"), "plan");
        end

        function fallbackKeepsAnExistingFile(testCase)
            % No hard links and a file already there -> error, and "first" stays.
            f = testCase.write("plan.csv", "first");
            tmp = testCase.write("t4.csv", "second");
            no_links = @(~, ~) error("test:noLinks", "The parameter is incorrect");
            testCase.verifyError(@() place_new_file_rev1(tmp, f, link_fn=no_links), "retune:placeFile");
            testCase.verifyEqual(readlines(f, EmptyLineRule="skip"), "first");
        end
    end
end
