classdef test_pipeline_helpers_rev1 < matlab.unittest.TestCase
    %TEST_PIPELINE_HELPERS_REV1 Pipeline helpers: file hashes,
    %   stage skipping, and running a step script with its inputs set.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function fileHashIsSha256OfTheBytes(testCase)
            % SHA-256 of the 3 bytes "abc" (FIPS 180-2 test vector).
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            f = fullfile(tmp.Folder, "abc.txt");
            fid = fopen(f, "w");
            fwrite(fid, uint8('abc'));
            fclose(fid);
            testCase.verifyEqual(file_sha256_rev1([], f), ...
                "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
        end

        function missingFileFails(testCase)
            testCase.verifyError(@() file_sha256_rev1([], "no_such_file.csv"), "retune:pipeline");
        end

        function stageSkipsOnlyWhenNothingChanged(testCase)
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            out = fullfile(tmp.Folder, "out.csv");
            writelines("a,b", out);
            m = fullfile(tmp.Folder, "stage_x.csv");
            testCase.verifyFalse(stage_up_to_date_rev1([], m, "h1"));       % never run
            stage_record_rev1([], m, "h1", out);
            testCase.verifyTrue(stage_up_to_date_rev1([], m, "h1"));        % same inputs, outputs there
            testCase.verifyFalse(stage_up_to_date_rev1([], m, "h2"));       % inputs changed
            delete(out);
            testCase.verifyFalse(stage_up_to_date_rev1([], m, "h1"));       % an output is gone
        end

        function scriptSeesItsInputs(testCase)
            % A script that keeps its default unless the input is set.
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(tmp.Folder));
            writelines(["if ~exist(""x_in"", ""var""), x_in = 1; end"
                "writelines(string(x_in), fullfile(out_dir, ""x.txt""));"], fullfile(tmp.Folder, "tiny_step_script.m"));
            run_script_rev1([], "tiny_step_script", struct(x_in=42, out_dir=string(tmp.Folder)));
            testCase.verifyEqual(readlines(fullfile(tmp.Folder, "x.txt"), EmptyLineRule="skip"), "42");
            run_script_rev1([], "tiny_step_script", struct(out_dir=string(tmp.Folder)));
            testCase.verifyEqual(readlines(fullfile(tmp.Folder, "x.txt"), EmptyLineRule="skip"), "1");
        end
    end
end
