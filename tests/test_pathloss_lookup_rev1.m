classdef test_pathloss_lookup_rev1 < matlab.unittest.TestCase
    %TEST_PATHLOSS_LOOKUP_REV1 ITM values from a path loss stage workbook
    %   go to the right pair and the right end (red team RT-08: a swap of the
    %   two takeoff angles went unnoticed). Made-up pairs.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function valuesLandOnTheirPair(testCase)
            % Lookup rows in another order than the pairs; each pair takes its
            % own row: (B to A) 140 dB, tx angle -0.2, rx angle 0.3.
            f = fullfile(tempdir, "lookup_" + string(matlab.lang.internal.uuid()) + ".csv");
            c = onCleanup(@() delete(f));
            writetable(table(["B"; "A"], ["A"; "B"], ["140"; "130"], ["-0.2"; "0.1"], ["0.3"; "-0.4"], ...
                VariableNames=["tx_serial", "rx_serial", "pathloss_db", "elev_tx_deg", "elev_rx_deg"]), f);
            screen = table(["A"; "B"; "A"], ["B"; "A"; "C"], VariableNames=["tx_serial", "rx_serial"]);
            map = table([2; 1], VariableNames="screen_row");
            pl = pathloss_lookup_rev1([], f, screen, map);
            testCase.verifyEqual(pl.screen_row, [2; 1]);
            testCase.verifyEqual(pl.pathloss_db, [140; 130]);
            testCase.verifyEqual(pl.elev_tx_deg, [-0.2; 0.1]);
            testCase.verifyEqual(pl.elev_rx_deg, [0.3; -0.4]);
        end

        function missingPathStops(testCase)
            f = fullfile(tempdir, "lookup_" + string(matlab.lang.internal.uuid()) + ".csv");
            c = onCleanup(@() delete(f));
            writetable(table("A", "B", "130", "0.1", "-0.4", ...
                VariableNames=["tx_serial", "rx_serial", "pathloss_db", "elev_tx_deg", "elev_rx_deg"]), f);
            screen = table(["A"; "A"], ["B"; "C"], VariableNames=["tx_serial", "rx_serial"]);
            map = table([1; 2], VariableNames="screen_row");
            testCase.verifyError(@() pathloss_lookup_rev1([], f, screen, map), "retune:pathlossLookup");
        end
    end
end
