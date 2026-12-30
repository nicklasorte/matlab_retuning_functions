classdef test_start_retune_rev1 < matlab.unittest.TestCase
    %TEST_START_RETUNE_REV1 The one-file starter: its settings checks, its file handling, and the made-up example.
    %   A download needs the network, so these tests stop before it, or give
    %   the starter a folder that is already there. A full check is a run of
    %   init_retune_starter_rev1.m in an empty folder.

    properties
        tmp
    end

    methods (TestMethodSetup)
        function set_up(testCase)
            root = fullfile(fileparts(mfilename("fullpath")), "..");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods (Test)
        function badSettingsStopBeforeADownload(testCase)
            f = fullfile(testCase.tmp, "a.xlsx");
            writelines("x", f);
            t = fullfile(testCase.tmp, "a.txt");
            writelines("x", t);
            bad = {{"speed", 1}, {"rev_number", -1}, {"rev_number", 1.5}, {"workers", "two"}, {"workers", -1}, {"version", "newest"}, ...
                {"check_only", "yes"}, {"gmf_excel", f}, {"inputs_excel", f}, {"pathloss_excel", f}, ...
                {"gmf_excel", f, "inputs_excel", "nowhere.xlsx"}, {"gmf_excel", f, "inputs_excel", t}, {"rev_number"}};
            for b = bad
                testCase.verifyError(@() start_retune_rev1("folder", testCase.tmp, b{1}{:}), "retuneStart:Settings");
            end
            testCase.verifyFalse(isfolder(fullfile(testCase.tmp, "code")));
            testCase.verifyFalse(isfolder(fullfile(testCase.tmp, "runs")));
        end

        function filesThatArentADownloadStay(testCase)
            d = fullfile(testCase.tmp, "code", "matlab_retuning_functions");
            mkdir(d);
            writelines("mine", fullfile(d, "notes.txt"));
            testCase.verifyError(@() start_retune_rev1("folder", testCase.tmp), "retuneStart:Download");
            testCase.verifyEqual(readlines(fullfile(d, "notes.txt"), EmptyLineRule="skip"), "mine");
        end

        function initFileUsesTheFunctionsSettings(testCase)
            % The user's file: a pinned commit, a path loss workbook named
            % for its rev number, and only settings that the function has.
            root = fullfile(fileparts(mfilename("fullpath")), "..");
            txt = string(fileread(fullfile(root, "init_retune_starter_rev1.m")));
            rev = regexp(txt, "\nrev_number=(\d+);", "tokens", "once");
            testCase.verifySubstring(txt, "pathloss_excel='stage_2a_pathloss_rev" + rev + ".xlsx';");
            testCase.verifyNotEmpty(regexp(txt, "\nversion='[0-9a-f]{7,40}';", "once"));
            testCase.verifySubstring(txt, "check_only=false;");
            call = extractBetween(txt, "result=start_retune_rev1(", ");");
            names = string(regexp(call, "'(\w+)'", "tokens"));
            fun = string(fileread(fullfile(root, "start_retune_rev1.m")));
            has = string(regexp(fun, "\ns\.(\w+)\s+=", "tokens"));
            testCase.verifyNumElements(names, 10);
            testCase.verifyTrue(all(ismember(names, has)), strjoin(setdiff(names, has), ", "));
        end

        function exampleRunsThePipeline(testCase)
            % The made-up Excel files through the pipeline, with the sibling
            % clones as the code. By hand: five records at three sites; both
            % ASRs leave 2700-2800 MHz for 2800-2900 MHz and the weather
            % radar for 2900-3000 MHz.
            old = path;
            testCase.addTeardown(@path, old);
            L = retune_test_laydown_rev1(testCase, fullfile(testCase.tmp, "laydown"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(fileparts(mfilename("fullpath")), "..", "examples")));
            w = warning("off", "mag_pair:equalRates");
            testCase.addTeardown(@warning, w);
            [gmf, inputs] = make_retune_example_rev1(fullfile(testCase.tmp, "example"), ...
                fullfile(L.root, "matlab_retuning_linkbudget", "tests", "fixtures", "config"));
            ext = fullfile(testCase.tmp, "ext");
            lines = "name,url,ref,paths,purpose";
            for k = 1:height(L.deps)
                g = fullfile(ext, L.deps.name(k), ".git");
                mkdir(g);
                writelines(retune_head_commit_rev1(fullfile(L.root, L.deps.name(k))), fullfile(g, "HEAD"));
                lines(end+1, 1) = L.deps.name(k) + ",https://example.invalid/x.git," + L.deps.ref(k) + ",.,made up"; %#ok<AGROW> five rows
            end
            deps = fullfile(testCase.tmp, "deps.csv");
            writelines(lines, deps);
            args = {"gmf_xlsx", gmf, "inputs_xlsx", inputs, "rev", 1, "states", "all", "work_root", testCase.tmp, "deps_csv", deps, ...
                "use_pool", false, "code_folder", ext, "cache_dir", fullfile(testCase.tmp, "cache")}; %#ok<NASGU> used in evalc
            [~, out] = evalc("retune_pipeline_rev1([], args{:})");
            p1 = readtable(out.plan_step1_csv, TextType="string");
            p2 = readtable(out.plan_step2_csv, TextType="string");
            wx = p1.new_freq_mhz(startsWith(p1.radar_id, "C "));
            atc = p2.new_freq_mhz(startsWith(p2.radar_id, "FAA"));
            testCase.verifyNumElements(wx, 1);
            testCase.verifyTrue(wx >= 2900 && wx <= 3000);
            testCase.verifyNumElements(atc, 4);
            testCase.verifyTrue(all(atc >= 2800 & atc <= 2900));
        end
    end
end
