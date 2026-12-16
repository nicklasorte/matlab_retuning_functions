classdef test_write_plan_csv_rev1 < matlab.unittest.TestCase
    %TEST_WRITE_PLAN_CSV_REV1 The final frequency plan and its delta F
    %   check written to CSV files.

    properties
        s
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_check(testCase)
            radars = table((1:4)', [true; true; false; false], [2750; 2760; 2850; 2855], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz"]);
            edges = table([1; 2; 1; 3; 3], [2; 1; 3; 2; 4], [20; 30; 40; 15; 10], ...
                VariableNames=["tx", "rx", "required_mhz"]);
            testCase.s = check_plan_delta_f_rev1([], radars, edges, [2900; 2800; 2850; 2855]);
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = string(f.Folder);
        end
    end

    methods (Test)
        function writesPlanAndCheck(testCase)
            % Plan file: one row per radar, new frequency, moved flag, and
            % its smallest margin (radar 1: rows 1-3 margins 30, 20, 10 ->
            % 10). Check file: one row per directed delta F row (5).
            out = fullfile(testCase.folder, "plan_test.csv");
            files = write_plan_csv_rev1([], testCase.s, out, run_id="unit");
            testCase.verifyEqual(files.plan, out);
            testCase.verifyTrue(isfile(files.check));
            P = readtable(files.plan, TextType="string");
            testCase.verifyEqual(height(P), 4);
            testCase.verifyEqual(P.new_freq_mhz, [2900; 2800; 2850; 2855]);
            testCase.verifyEqual(P.moved, [1; 1; 0; 0]);
            testCase.verifyEqual(P.min_margin_mhz(1), 10);
            testCase.verifyEqual(unique(P.run_id), "unit");
            testCase.verifyEqual(unique(P.all_pass), 1);
            C = readtable(files.check, TextType="string");
            testCase.verifyEqual(height(C), 5);
            testCase.verifyEqual(C.margin_mhz, [30; 20; 10; 35; -5]);
        end

        function extraColumnsJoinByRadarId(testCase)
            % extra: radar 2 flagged, radar 4 not listed -> 0 by default.
            % Rows given out of order (2, 1, 3) still join by radar_id:
            % expected stuck_regardless = [0; 1; 0; 0].
            out = fullfile(testCase.folder, "plan_extra.csv");
            X = table([2; 1; 3], [true; false; false], VariableNames=["radar_id", "stuck_regardless"]);
            files = write_plan_csv_rev1([], testCase.s, out, extra=X);
            P = readtable(files.plan, TextType="string");
            testCase.verifyEqual(P.stuck_regardless, [0; 1; 0; 0]);
            testCase.verifyEqual(P.Properties.VariableNames{end}, 'stuck_regardless');
        end

        function extraNeedsKnownRadars(testCase)
            % A radar_id that isn't in the plan is an input error.
            out = fullfile(testCase.folder, "plan_bad.csv");
            X = table(9, true, VariableNames=["radar_id", "stuck_regardless"]);
            testCase.verifyError(@() write_plan_csv_rev1([], testCase.s, out, extra=X), "retune:planCsv");
        end

        function numbersRoundTripExactly(testCase)
            % required 10.183333333333245 MHz gives margins that need
            % all 17 significant digits; read back, they must be identical.
            radars = table([1; 2], [true; false], [2750; 2850], VariableNames=["radar_id", "moving", "current_freq_mhz"]);
            edges = table(1, 2, 10.183333333333245, VariableNames=["tx", "rx", "required_mhz"]);
            s2 = check_plan_delta_f_rev1([], radars, edges, [2805.25; 2850]);
            out = fullfile(testCase.folder, "plan_exact.csv");
            files = write_plan_csv_rev1([], s2, out);
            C = readtable(files.check);
            testCase.verifyEqual(C.margin_mhz, s2.rows.margin_mhz);
            testCase.verifyEqual(C.required_mhz, 10.183333333333245);
            P = readtable(files.plan);
            testCase.verifyEqual(P.new_freq_mhz, [2805.25; 2850]);
        end

        function noLonePlanFile(testCase)
            % if the check file can't be placed (here it already
            % exists), the plan file must not be left behind.
            out = fullfile(testCase.folder, "plan_lone.csv");
            fid = fopen(fullfile(testCase.folder, "plan_lone_delta_f_check.csv"), "w");
            fclose(fid);
            testCase.verifyError(@() write_plan_csv_rev1([], testCase.s, out), "retune:planCsv");
            testCase.verifyFalse(isfile(out));
        end

        function placementNeverOverwrites(testCase)
            % with the up-front existence check defeated (isfile
            % shadowed to return false), the placement itself must refuse
            % an existing plan file and keep its content.
            out = fullfile(testCase.folder, "plan_race.csv");
            fid = fopen(out, "w");
            fprintf(fid, "keep");
            fclose(fid);
            shadow = fullfile(testCase.folder, "shadow_isfile");
            mkdir(shadow);
            fid = fopen(fullfile(shadow, "isfile.m"), "w");
            fprintf(fid, "function tf = isfile(varargin)\ntf = false;\nend\n");
            fclose(fid);
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(shadow));
            testCase.verifyError(@() write_plan_csv_rev1([], testCase.s, out), "retune:planCsv");
            testCase.verifyEqual(fileread(out), 'keep');
        end

        function noTempFilesLeft(testCase)
            out = fullfile(testCase.folder, "plan_tmp.csv");
            write_plan_csv_rev1([], testCase.s, out);
            d = dir(fullfile(testCase.folder, "*"));
            names = string({d(~[d.isdir]).name});
            testCase.verifyEqual(sort(names), sort(["plan_tmp.csv", "plan_tmp_delta_f_check.csv"]));
        end

        function refusesExistingFile(testCase)
            % A plan file is never overwritten silently.
            out = fullfile(testCase.folder, "plan_dup.csv");
            write_plan_csv_rev1([], testCase.s, out);
            testCase.verifyError(@() write_plan_csv_rev1([], testCase.s, out), "retune:planCsv");
        end

        function needsCsvName(testCase)
            testCase.verifyError(@() write_plan_csv_rev1([], testCase.s, fullfile(testCase.folder, "plan.txt")), ...
                "retune:planCsv");
        end
    end
end
