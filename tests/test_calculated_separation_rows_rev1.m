classdef test_calculated_separation_rows_rev1 < matlab.unittest.TestCase
    % calculated_separation_rows_rev1: link budget rows from the calculated
    % separation only (Nick, December 18, 2026: "This should just be
    % another Column that we read from the spreadsheet, which is just the
    % calculated separation and then it doesn't take the littler of the
    % calculated and actual gmf separation"). Made-up pairs.
    properties
        tmp
    end
    methods (TestMethodSetup)
        function setup(testCase)
            addpath(fullfile(fileparts(fileparts(mfilename("fullpath"))), "src", "pipeline"));
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.tmp = f.Folder;
        end
    end
    methods (Test)
        function rowsFromTheCalculatedColumn(testCase)
            % Evaluated pairs (calculated, required by the link budget):
            %   A->B 5, 0 (GMF cap to 0: not in the link budget file) -> 5
            %   B->A 150, 100 -> 100 (ceiling)
            %   A->C NaN (no working separation), 100 -> 100 (ceiling)
            %   C->A 20, 20 -> 20
            %   B->C 0, 0 -> no row
            % By hand: 4 rows, [5; 100; 100; 20]; capped_at_ceiling
            % [false; true; true; false]; capped_at_gmf all false.
            E = table(["A"; "B"; "A"; "C"; "B"], ["B"; "A"; "C"; "A"; "C"], [5; 150; NaN; 20; 0], [0; 100; 100; 20; 0], ...
                VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz", "delta_f_required_mhz"]);
            f = fullfile(testCase.tmp, "lb_evaluated.csv");
            writetable(E, f);
            L = calculated_separation_rows_rev1([], f, 100);
            testCase.verifyEqual(L.tx_gmf_serial, ["A"; "B"; "A"; "C"]);
            testCase.verifyEqual(L.rx_gmf_serial, ["B"; "A"; "C"; "A"]);
            testCase.verifyEqual(L.delta_f_required_mhz, [5; 100; 100; 20]);
            testCase.verifyEqual(L.capped_at_ceiling, [false; true; true; false]);
            testCase.verifyEqual(L.capped_at_gmf, false(4, 1));
            % The same from a gzipped file.
            gzip(f); delete(f);
            L2 = calculated_separation_rows_rev1([], f + ".gz", 100);
            testCase.verifyEqual(L2.delta_f_required_mhz, [5; 100; 100; 20]);
        end

        function stopsOnBadInputs(testCase)
            f = fullfile(testCase.tmp, "e.csv");
            writetable(table("A", "B", 5, VariableNames=["tx_serial", "rx_serial", "x"]), f);
            testCase.verifyError(@() calculated_separation_rows_rev1([], f, 100), "retune:calculatedSeparation");
            testCase.verifyError(@() calculated_separation_rows_rev1([], fullfile(testCase.tmp, "none.csv"), 100), "retune:calculatedSeparation");
            writetable(table("A", "B", 5, VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), f);
            testCase.verifyError(@() calculated_separation_rows_rev1([], f, 0), "retune:calculatedSeparation");
        end
    end
end
