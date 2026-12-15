classdef test_retune_stage_hash_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STAGE_HASH_REV1 Stage fingerprints (red team RT-07, RT-08,
    %   December 15, 2026): every stage's hash covers all the pipeline code
    %   (retune_code_hash_rev1), ignores where the cache is kept, path
    %   separators, and CR LF vs LF, and changes with anything else.

    properties
        work
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_work(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.work = string(f.Folder);
            mkdir(fullfile(testCase.work, "code", "src", "optimize"));
            mkdir(fullfile(testCase.work, "code", "src", "pipeline"));
            test_retune_stage_hash_rev1.put(fullfile(testCase.work, "code", "src", "optimize", "solver_x.m"), "function y = solver_x(x)" + newline + "y = x;" + newline + "end" + newline);
            test_retune_stage_hash_rev1.put(fullfile(testCase.work, "code", "src", "pipeline", "step_x.m"), "function step_x()" + newline + "end" + newline);
            test_retune_stage_hash_rev1.put(fullfile(testCase.work, "code", "src", "optimize", "notes.txt"), "not code" + newline);
            test_retune_stage_hash_rev1.put(fullfile(testCase.work, "in.csv"), "a,b" + newline + "1,2" + newline);
        end
    end

    methods (Static)
        function put(file, text)
            fid = fopen(file, "w");
            fwrite(fid, char(text), "char");
            fclose(fid);
        end
    end

    methods (Test)
        function codeHashCoversEverySourceFile(testCase)
            % Editing a solver the stage wrapper calls changes the code hash,
            % so the stage reruns (RT-07: a solver fix had left an old plan).
            root = fullfile(testCase.work, "code");
            h1 = retune_code_hash_rev1([], root);
            test_retune_stage_hash_rev1.put(fullfile(root, "src", "optimize", "solver_x.m"), "function y = solver_x(x)" + newline + "y = 2*x;" + newline + "end" + newline);
            h2 = retune_code_hash_rev1([], root);
            testCase.verifyNotEqual(h1, h2);
        end

        function codeHashIgnoresLineEndingsAndOtherFiles(testCase)
            root = fullfile(testCase.work, "code");
            h1 = retune_code_hash_rev1([], root);
            test_retune_stage_hash_rev1.put(fullfile(root, "src", "optimize", "notes.txt"), "changed" + newline);
            test_retune_stage_hash_rev1.put(fullfile(root, "src", "pipeline", "step_x.m"), "function step_x()" + char([13 10]) + "end" + char([13 10]));
            testCase.verifyEqual(retune_code_hash_rev1([], root), h1);
        end

        function settingsThatDontChangeResultsStayOut(testCase)
            % cache_dir is where results are kept, not what they are; paths
            % are relative to the work folder with "/" on every machine.
            w = testCase.work;
            files = fullfile(w, "in.csv");
            a = retune_stage_hash_rev1([], w, files, struct(out_folder=fullfile(w, "data", "step2"), cache_dir="C:\cache\a", n=3), "c1");
            b = retune_stage_hash_rev1([], w, files, struct(out_folder=w + filesep + "data\step2", cache_dir="/Users/x/cache", n=3), "c1");
            testCase.verifyEqual(a, b);
        end

        function resultSettingsAndCodeGoIn(testCase)
            w = testCase.work;
            files = fullfile(w, "in.csv");
            a = retune_stage_hash_rev1([], w, files, struct(n=3), "c1");
            testCase.verifyNotEqual(a, retune_stage_hash_rev1([], w, files, struct(n=4), "c1"));   % a setting
            testCase.verifyNotEqual(a, retune_stage_hash_rev1([], w, files, struct(n=3), "c2"));   % the code
            test_retune_stage_hash_rev1.put(files, "a,b" + newline + "1,3" + newline);
            testCase.verifyNotEqual(a, retune_stage_hash_rev1([], w, files, struct(n=3), "c1"));   % an input file
        end

        function inputLineEndingsDontMatter(testCase)
            w = testCase.work;
            files = fullfile(w, "in.csv");
            a = retune_stage_hash_rev1([], w, files, struct(n=3), "c1");
            test_retune_stage_hash_rev1.put(files, "a,b" + char([13 10]) + "1,2" + char([13 10]));
            testCase.verifyEqual(retune_stage_hash_rev1([], w, files, struct(n=3), "c1"), a);
        end
    end
end
