classdef test_stage_workbook_rev1 < matlab.unittest.TestCase
    %TEST_STAGE_WORKBOOK_REV1 One workbook per pipeline stage, so someone
    %   with only the Excel files can skip a stage (Nick, December 15, 2026:
    %   "a separate excel for each large piece of data", "for all the
    %   stages"). Made-up files in a temporary work folder.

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
            mkdir(fullfile(testCase.work, "data", "s", "sub"));
            % Text that readtable would change if it guessed types: leading
            % zeros, a commit that looks like a number, an empty value.
            % Pipeline CSVs are written by writetable, so this one is too.
            writetable(table(["007"; "010"], ["08081e4"; "1e3"], [1.5; NaN], ["hello"; "a, b"], [true; false], ...
                VariableNames=["id", "commit", "x", "note", "flag"]), fullfile(testCase.work, "data", "s", "a.csv"));
            test_stage_workbook_rev1.put(fullfile(testCase.work, "data", "s", "sub", "b.csv"), ...
                "k,v" + newline + join("r" + (1:7)' + "," + (1:7)', newline) + newline);
            test_stage_workbook_rev1.put(fullfile(testCase.work, "data", "s", "sub", "note.txt"), ...
                "line one" + newline + "line, two" + newline);
            stage_record_rev1([], fullfile(testCase.work, "data", "stage_x.csv"), "h1", ...
                ["data/s/a.csv"; "data/s/sub/b.csv"]);
        end
    end

    methods (Static)
        function put(file, text)
            fid = fopen(file, "w");
            fwrite(fid, char(text), "char");
            fclose(fid);
        end

        function t = get(file)
            fid = fopen(file, "r");
            t = fread(fid, Inf, "*uint8")';
            fclose(fid);
        end
    end

    methods (Test)
        function lineEndingsDontChangeTheHash(testCase)
            % The same text with Windows (CR LF) and Mac (LF) line endings:
            % different bytes, the same hash once line endings are ignored.
            a = fullfile(testCase.work, "lf.csv");
            b = fullfile(testCase.work, "crlf.csv");
            test_stage_workbook_rev1.put(a, "x,y" + newline + "1,2" + newline);
            test_stage_workbook_rev1.put(b, "x,y" + char([13 10]) + "1,2" + char([13 10]));
            h = file_sha256_rev1([], [a; b]);
            testCase.verifyNotEqual(h(1), h(2));
            hn = file_sha256_rev1([], [a; b], normalize_eol=true);
            testCase.verifyEqual(hn(1), hn(2));
            testCase.verifyEqual(hn(1), h(1));          % LF files hash as before
        end

        function roundTripIsByteExact(testCase)
            w = testCase.work;
            wb = fullfile(w, "data", "stage_x_rev1.xlsx");
            m = fullfile(w, "data", "stage_x.csv");
            files = ["data/s/a.csv"; "data/s/sub/b.csv"; "data/s/sub/note.txt"];
            before = arrayfun(@(f) {test_stage_workbook_rev1.get(fullfile(w, f))}, files);
            stage_workbook_write_rev1([], wb, m, w, extra="data/s/sub/note.txt", max_rows=3);
            testCase.verifyTrue(isfile(wb));
            sh = string(sheetnames(wb));
            testCase.verifyTrue(any(sh == "files"));
            testCase.verifyGreaterThanOrEqual(nnz(startsWith(sh, "f2_")), 3);   % 7 rows at 3 a sheet
            % A new machine: no outputs, no stage record, only the workbook.
            rmdir(fullfile(w, "data", "s"), "s");
            delete(m);
            tf = stage_workbook_restore_rev1([], wb, m, "h1", w);
            testCase.verifyTrue(tf);
            for k = 1:numel(files)
                testCase.verifyEqual(test_stage_workbook_rev1.get(fullfile(w, files(k))), before{k}, files(k));
            end
            here = pwd;
            back = onCleanup(@() cd(here));
            cd(w);
            testCase.verifyTrue(stage_up_to_date_rev1([], m, "h1"));       % recorded as done
            M = readtable(m, TextType="string", Delimiter=",");
            testCase.verifyEqual(sort(M.output), sort(files(1:2)));         % the extra file isn't an output
        end

        function fileThatDoesNotRoundTripIsRefused(testCase)
            % A hand-made CSV that writetable doesn't reproduce byte for byte
            % (it quotes every value in a column with a comma in one value):
            % restoring it fails loudly and moves nothing into place.
            w = testCase.work;
            test_stage_workbook_rev1.put(fullfile(w, "data", "s", "a.csv"), ...
                "id,note" + newline + "1,hello" + newline + "2,""a, b""" + newline);
            wb = fullfile(w, "data", "stage_x_rev1.xlsx");
            m = fullfile(w, "data", "stage_x.csv");
            stage_workbook_write_rev1([], wb, m, w);
            delete(fullfile(w, "data", "s", "a.csv"));
            testCase.verifyError(@() stage_workbook_restore_rev1([], wb, m, "h1", w), "retune:stageWorkbook");
            testCase.verifyFalse(isfile(fullfile(w, "data", "s", "a.csv")));
            testCase.verifyEmpty(dir(fullfile(w, "data", "s", "*.csv")));   % no temporary files left
        end

        function lookupWorkbookCarriesOnlyItsFiles(testCase)
            % only=...: the workbook holds just the lookup file (Nick,
            % December 15, 2026: the minimum data the pipeline needs).
            % Restoring it writes that file, returns its path, and doesn't
            % record the stage as done, so the caller runs the stage with it.
            w = testCase.work;
            wb = fullfile(w, "data", "stage_x_rev1.xlsx");
            m = fullfile(w, "data", "stage_x.csv");
            before = test_stage_workbook_rev1.get(fullfile(w, "data", "s", "sub", "b.csv"));
            stage_workbook_write_rev1([], wb, m, w, only="data/s/sub/b.csv");
            sh = string(sheetnames(wb));
            testCase.verifyEqual(sort(sh), sort(["files"; "f1_1"]));        % one file, nothing else
            rmdir(fullfile(w, "data", "s"), "s");
            delete(m);
            [tf, lookup] = stage_workbook_restore_rev1([], wb, m, "h1", w);
            testCase.verifyTrue(tf);
            testCase.verifyEqual(lookup, fullfile(w, "data/s/sub/b.csv"));
            testCase.verifyEqual(test_stage_workbook_rev1.get(lookup), before);
            testCase.verifyFalse(isfile(m));                                 % stage not marked done
            testCase.verifyFalse(isfile(fullfile(w, "data", "s", "a.csv"))); % outputs not carried
        end

        function otherInputsAreNotRestored(testCase)
            w = testCase.work;
            wb = fullfile(w, "data", "stage_x_rev1.xlsx");
            m = fullfile(w, "data", "stage_x.csv");
            stage_workbook_write_rev1([], wb, m, w);
            rmdir(fullfile(w, "data", "s"), "s");
            delete(m);
            testCase.verifyFalse(stage_workbook_restore_rev1([], wb, m, "h2", w));
            testCase.verifyFalse(isfolder(fullfile(w, "data", "s")));       % nothing written
            testCase.verifyFalse(isfile(m));
        end

        function noWorkbookNoRestore(testCase)
            w = testCase.work;
            testCase.verifyFalse(stage_workbook_restore_rev1([], fullfile(w, "none.xlsx"), fullfile(w, "data", "stage_x.csv"), "h1", w));
        end

        function workbookHashIsReadable(testCase)
            % stage_workbook_hash_rev1 gives the input hash a workbook was made with,
            % so the pipeline can tell whether an existing workbook is current.
            w = testCase.work;
            wb = fullfile(w, "data", "stage_x_rev1.xlsx");
            testCase.verifyEqual(stage_workbook_hash_rev1([], wb), "");
            stage_workbook_write_rev1([], wb, fullfile(w, "data", "stage_x.csv"), w);
            testCase.verifyEqual(stage_workbook_hash_rev1([], wb), "h1");
        end
    end
end
