classdef test_workbook_io_rev1 < matlab.unittest.TestCase
    %TEST_WORKBOOK_IO_REV1 CSV files to one workbook (a sheet each) and back,
    %   with every value kept as written: text that looks like a number
    %   (a commit like 08081e4, a serial with leading zeros), empty cells,
    %   and commas inside quoted text. Made-up tables.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Static)
        function T = read_text(f)
            o = detectImportOptions(f, Delimiter=",", VariableNamingRule="preserve");
            o.VariableNamesLine = 1;
            o.DataLines = [2 Inf];
            o = setvartype(o, "string");
            T = readtable(f, o);
        end
    end

    methods (Test)
        function roundTripKeepsEveryValue(testCase)
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            a = fullfile(tmp, "alpha_rev1.csv");
            b = fullfile(tmp, "beta_rev1.csv");
            writelines(["name,ref,value,note"; "x,08081e4,1.5,""a, b"""; "y,007,-6,"; "z,1e3,NaN,text"], a);
            writelines(["setting,value"; "ceiling,100"], b);
            wb = fullfile(tmp, "inputs.xlsx");
            pack_csvs_to_workbook_rev1([], [a; b], ["alpha"; "beta"], wb);
            testCase.verifyEqual(string(sheetnames(wb)), ["alpha"; "beta"]);
            out = fullfile(tmp, "out");
            files = unpack_workbook_rev1([], wb, out, ["alpha"; "beta"], ["alpha_rev1.csv"; "beta_rev1.csv"]);
            testCase.verifyEqual(files, [fullfile(out, "alpha_rev1.csv"); fullfile(out, "beta_rev1.csv")]);
            % Every cell, as text, equals the original (08081e4 and 007 stay text; the empty note stays empty).
            Ta = testCase.read_text(a);
            Ua = testCase.read_text(files(1));
            testCase.verifyEqual(Ua.Properties.VariableNames, Ta.Properties.VariableNames);
            testCase.verifyEqual(fillmissing(Ua{:, :}, "constant", ""), fillmissing(Ta{:, :}, "constant", ""));
            testCase.verifyEqual(Ua.ref, ["08081e4"; "007"; "1e3"]);
            testCase.verifyEqual(testCase.read_text(files(2)), testCase.read_text(b));
        end

        function unpackIsRepeatable(testCase)
            % Same workbook, same bytes out, so an input hash doesn't change.
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            a = fullfile(tmp, "a.csv");
            writelines(["k,v"; "p,1"; "q,2"], a);
            wb = fullfile(tmp, "w.xlsx");
            pack_csvs_to_workbook_rev1([], a, "a", wb);
            f1 = unpack_workbook_rev1([], wb, fullfile(tmp, "o1"), "a", "a.csv");
            f2 = unpack_workbook_rev1([], wb, fullfile(tmp, "o2"), "a", "a.csv");
            testCase.verifyEqual(fileread(f1), fileread(f2));
        end

        function missingSheetFails(testCase)
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            a = fullfile(tmp, "a.csv");
            writelines(["k,v"; "p,1"], a);
            wb = fullfile(tmp, "w.xlsx");
            pack_csvs_to_workbook_rev1([], a, "a", wb);
            testCase.verifyError(@() unpack_workbook_rev1([], wb, tmp, ["a"; "nope"], ["a.csv"; "n.csv"]), "retune:workbook");
        end

        function longSheetNameFails(testCase)
            % Excel allows 31 characters in a sheet name.
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            a = fullfile(tmp, "a.csv");
            writelines(["k,v"; "p,1"], a);
            testCase.verifyError(@() pack_csvs_to_workbook_rev1([], a, string(repmat('s', 1, 32)), fullfile(tmp, "w.xlsx")), "retune:workbook");
        end
    end
end
