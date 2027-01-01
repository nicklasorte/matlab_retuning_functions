classdef test_argument_checks_rev1 < matlab.unittest.TestCase
    % Input checks of the shared helpers in src/basic, and the output check
    % of the separation tables (must_be_separation_table_rev1). Made-up
    % values only.
    properties
        tmp
    end
    methods (TestClassSetup)
        function add_path(testCase)
            here = fileparts(mfilename("fullpath"));
            for d = ["basic", "pipeline", "optimize"]
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", d)));
            end
        end
    end
    methods (TestMethodSetup)
        function make_folder(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.tmp = f.Folder;
        end
    end
    methods (Test)
        function badFileNamesStop(testCase)
            % Before the checks, a name that exist() rejects made these four
            % retry forever. By hand: [] and a 1-by-2 string are not one
            % name; "" is an empty name.
            for f = {@simple_persistent_var_exist, @persisent_file_exist_app, @persistent_var_exist_with_corruption, @(a, n) persistent_delete_rev1(a, n)}
                testCase.verifyError(@() f{1}([], []), "MATLAB:validators:mustBeTextScalar");
                testCase.verifyError(@() f{1}([], ["a", "b"]), "MATLAB:validators:mustBeTextScalar");
                testCase.verifyError(@() f{1}([], ""), "MATLAB:validators:mustBeNonzeroLengthText");
            end
        end

        function appHandleIsNotChecked(testCase)
            % The app can be [], NaN(1), or an app object (a struct here).
            f = fullfile(testCase.tmp, "a.txt"); writelines("x", f);
            for app = {[], NaN(1), struct(a=1)}
                testCase.verifyEqual(simple_persistent_var_exist(app{1}, f), 2);
                testCase.verifyEqual(persisent_file_exist_app(app{1}, char(f)), 2);
            end
        end

        function flagsAreZeroOrOne(testCase)
            testCase.verifyError(@() disp_progress_in_parfor([], "x", 2), "MATLAB:validators:mustBeMember");
            testCase.verifyError(@() server_status_rev2([], 2), "MATLAB:validators:mustBeMember");
            testCase.verifyError(@() start_parpool_poolsize_app([], 2, 1), "MATLAB:validators:mustBeMember");
            testCase.verifySubstring(evalc('disp_progress_in_parfor([], "shown", false)'), "shown");
        end

        function poolSizeIsCheckedOnlyForAPool(testCase)
            % Serial: the number of workers isn't used, so NaN, [] or none
            % passes, and cores is 1. Parallel: 0, 1.5, NaN and [] stop
            % before any pool opens.
            for w = {{NaN}, {[]}, {}}
                [~, p, cores] = evalc('start_parpool_poolsize_app([], 0, w{1}{:})');
                testCase.verifyEmpty(p);
                testCase.verifyEqual(cores, 1);
            end
            for w = {0, 1.5, NaN, []}
                testCase.verifyError(@() start_parpool_poolsize_app([], 1, w{1}), "start_parpool_poolsize_app:workers");
            end
        end

        function messagesAreNeverRejected(testCase)
            % A message of any type shows, and never stops a run.
            testCase.verifySubstring(evalc('disp_progress([], 12)'), "12");
            testCase.verifySubstring(evalc('disp_TextArea_PastText(NaN(1), {''cell text''})'), "cell text");
        end

        function toolboxCheckNeedsNoApp(testCase)
            testCase.verifyEqual(check_ml_toolbox(), check_ml_toolbox([]));
        end

        function waitbarNeedsAStepCount(testCase)
            testCase.verifyError(@() ParForWaitbarCreateMH_time("m", -1), "MATLAB:validators:mustBeNonnegative");
            testCase.verifyError(@() ParForWaitbarCreateMH_time("m", NaN), "MATLAB:validators:mustBeFinite");
            testCase.verifyError(@() ParForWaitbarProgressMH_time(1, 4, "m", clock), "MATLAB:validators:mustBeA"); %#ok<CLOCK> the helper takes a clock vector
        end

        function separationTableCheck(testCase)
            % Passes: numbers at least 0, and an empty table with the
            % column. Stops: NaN, Inf, a negative value, text, a missing
            % column, not a table. By hand: the first bad row is 2.
            T = @(v) table(v, VariableNames="required_mhz");
            testCase.verifyWarningFree(@() must_be_separation_table_rev1(T([0; 5; 100]), "required_mhz"));
            testCase.verifyWarningFree(@() must_be_separation_table_rev1(T(zeros(0, 1)), "required_mhz"));
            for v = {[1; NaN], [1; Inf], [1; -1], ["1"; "2"], [1; 1i]}
                testCase.verifyError(@() must_be_separation_table_rev1(T(v{1}), "required_mhz"), "retune:separationTable");
            end
            testCase.verifyError(@() must_be_separation_table_rev1(T(1), "other"), "retune:separationTable");
            testCase.verifyError(@() must_be_separation_table_rev1(1, "required_mhz"), "retune:separationTable");
            try
                must_be_separation_table_rev1(T([1; NaN]), "required_mhz");
            catch e
                testCase.verifySubstring(e.message, "row 2");
            end
        end

        function badLinkBudgetRowStopsAtTheOutput(testCase)
            % A row with no required separation (NaN) used to pass through
            % scenario_link_budget_rev1. By hand: 5 stays 5; NaN stops.
            lb = @(v) table(v, VariableNames="delta_f_required_mhz");
            out = scenario_link_budget_rev1([], lb(5), struct(add_mhz=0));
            testCase.verifyEqual(out.delta_f_required_mhz, 5);
            testCase.verifyError(@() scenario_link_budget_rev1([], lb([5; NaN]), struct(add_mhz=0)), "retune:separationTable");
        end
    end
end
