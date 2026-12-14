classdef test_read_dependencies_rev1 < matlab.unittest.TestCase
    %TEST_READ_DEPENDENCIES_REV1 The dependency list reads whole and as
    %   text, even when a pinned commit looks like a number ("08081e4"
    %   reads as 8.081e7, and readtable's header guess then skipped rows).

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function numberLikeCommitsStayText(testCase)
            f = string(tempname) + ".csv";
            c = onCleanup(@() delete(f));
            writelines(["name,url,ref,paths,purpose,source"
                "a,https://x/a.git,fff8d03,src,""one, two"",s1"
                "b,https://x/b.git,08081e4,.,p2,s2"
                "c,https://x/c.git,1234567,src,p3,s3"], f);
            D = read_dependencies_rev1([], f);
            testCase.verifyEqual(height(D), 3);
            testCase.verifyEqual(D.ref, ["fff8d03"; "08081e4"; "1234567"]);
            testCase.verifyEqual(D.purpose(1), "one, two");
        end

        function realFileReadsWhole(testCase)
            % This repo's pipeline pins: one row per dependency, refs as text.
            here = fileparts(mfilename("fullpath"));
            f = fullfile(here, "..", "config", "pipeline_dependencies_rev1.csv");
            D = read_dependencies_rev1([], f);
            n = numel(readlines(f, EmptyLineRule="skip")) - 1;
            testCase.verifyEqual(height(D), n);
            testCase.verifyClass(D.ref, "string");
        end
    end
end
