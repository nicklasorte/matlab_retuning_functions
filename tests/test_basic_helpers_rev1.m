classdef test_basic_helpers_rev1 < matlab.unittest.TestCase
    % Shared helpers in src/basic, copied unchanged so the legacy GA chain
    % needs no other helper repo (Nick, December 18, 2026: "Let's not rely
    % on the basic function repo. Make or copy those folders to the
    % retuning or gmf public repo"). Made-up files only.
    properties
        tmp
    end
    methods (TestClassSetup)
        function add_path(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "basic")));
        end
    end
    methods (TestMethodSetup)
        function make_folder(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.tmp = f.Folder;
        end
    end
    methods (Test)
        function headlessMessagesPrint(testCase)
            % app = [] (a double) prints the message to the command window.
            % By hand: each call's output contains its message; the parfor
            % version prints only when parallel_flag is 0.
            testCase.verifySubstring(evalc('disp_progress([], "step one")'), "step one");
            testCase.verifySubstring(evalc('disp_TextArea_PastText([], "past text")'), "past text");
            testCase.verifySubstring(evalc('disp_progress_in_parfor([], "serial", 0)'), "serial");
            testCase.verifyEqual(strtrim(evalc('disp_progress_in_parfor([], "in parfor", 1)')), '');
        end

        function fileExistence(testCase)
            % exist(..., "file") is 2 for a file, 0 for none. By hand: 2 then 0
            % for both helpers.
            f = fullfile(testCase.tmp, "a.mat");
            x = 1; save(f, "x");
            testCase.verifyEqual(simple_persistent_var_exist([], f), 2);
            testCase.verifyEqual(persisent_file_exist_app([], f), 2);
            g = fullfile(testCase.tmp, "none.mat");
            testCase.verifyEqual(simple_persistent_var_exist([], g), 0);
            testCase.verifyEqual(persisent_file_exist_app([], g), 0);
        end

        function deleteIfThere(testCase)
            % Deletes a file that exists; a missing file is not an error.
            % By hand: the file is gone after the call; the second call
            % returns without error.
            f = fullfile(testCase.tmp, "b.mat");
            x = 1; save(f, "x");
            persistent_delete_rev1([], f);
            testCase.verifyFalse(isfile(f));
            persistent_delete_rev1([], f);
            testCase.verifyFalse(isfile(f));
        end

        function corruptFileIsDeleted(testCase)
            % A readable MAT-file: returns 2 and stays. A file named .mat that
            % isn't a MAT-file fails to load with "Unable to read", so it is
            % deleted and the function returns 0. By hand: 2, kept; 0, gone.
            f = fullfile(testCase.tmp, "good.mat");
            x = 1; save(f, "x");
            [~, v] = evalc('persistent_var_exist_with_corruption([], f)');
            testCase.verifyEqual(v, 2);
            testCase.verifyTrue(isfile(f));
            g = fullfile(testCase.tmp, "bad.mat");
            writelines("not a mat file", g);
            [~, v] = evalc('persistent_var_exist_with_corruption([], g)');
            testCase.verifyEqual(v, 0);
            testCase.verifyFalse(isfile(g));
            [~, v] = evalc('persistent_var_exist_with_corruption([], fullfile(testCase.tmp, "none.mat"))');
            testCase.verifyEqual(v, 0);
        end

        function serialPoolIsEmpty(testCase)
            % parallel_flag 0: no pool, an empty pool object and 1 core. By
            % hand: isempty true, cores 1.
            [~, p, cores] = evalc('start_parpool_poolsize_app([], 0, 2)');
            testCase.verifyEmpty(p);
            testCase.verifyEqual(cores, 1);
        end

        function toolboxCheckIsScalar(testCase)
            % Not deployed: true exactly when the Statistics and Machine
            % Learning Toolbox is installed.
            v = ver;
            expected = any(strcmp({v.Name}, 'Statistics and Machine Learning Toolbox'));
            testCase.verifyEqual(logical(check_ml_toolbox([])), expected);
        end

        function serverStatusDoesNothingWhenOff(testCase)
            % tf_server_status 0, or not a compiled app: no file is written
            % and the folder doesn't change. By hand: same folder, no new
            % files in it.
            here = pwd; c = onCleanup(@() cd(here));
            cd(testCase.tmp);
            before = dir(testCase.tmp);
            server_status_rev2([], 0);
            server_status_rev2([], 1);
            testCase.verifyEqual(string(pwd), string(testCase.tmp));
            testCase.verifyEqual(numel(dir(testCase.tmp)), numel(before));
        end

        function waitbarCountsSteps(testCase)
            % The waitbar's UserData counts the steps sent to the queue. By
            % hand: after 2 sends of 4 steps, UserData is 2.
            testCase.assumeTrue(usejava("jvm"), "no Java, no waitbar");
            [h, q] = ParForWaitbarCreateMH_time("test", 4);
            c = onCleanup(@() delete(h));
            send(q, 1); send(q, 1);
            t = tic;
            while get(h, "UserData") < 2 && toc(t) < 10
                drawnow; pause(0.05);
            end
            testCase.verifyEqual(get(h, "UserData"), 2);
        end
    end
end
