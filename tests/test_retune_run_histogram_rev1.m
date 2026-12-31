classdef test_retune_run_histogram_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_RUN_HISTOGRAM_REV1 Bands from the CP-SAT settings, the group text, and reuse. Made-up plan.

    properties
        run_dir
        c = struct(atc_family="ATC", nexrad_family="NEXRAD", core_band_mhz=[2700 2800], atc_band_mhz=[2800 2900], ...
            nexrad_band_mhz=[2800 3000], avoid_below_mhz=2810, nexrad_soft_top_mhz=3000)
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_run(testCase)
            d = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.run_dir = fullfile(d, "r1");
            mkdir(testCase.run_dir);
            T = table(["A"; "N"], [1; 2], ["ATC"; "NEXRAD"], ["R1"; "W"], [2710; 2720], [2805; 3000], [0; 0], ...
                VariableNames=["radar_id", "radar_group", "family", "radar_type", "current_freq_mhz", "new_freq_mhz", "released"]);
            writetable(T, fullfile(testCase.run_dir, "plan_r1.csv"));
        end
    end

    methods (Test)
        function savesBesideThePlanAndReuses(testCase)
            % The NEXRAD at 3000 MHz sits on the bands' last edge: the axis
            % runs 100 MHz past it, so it's drawn and nothing stops.
            f = retune_run_histogram_rev1([], run_dir=testCase.run_dir, cpsat=testCase.c, name="X", split="Movable=R1|R9");
            testCase.verifyEqual(f, fullfile(testCase.run_dir, "plan_histogram_r1.png"));
            testCase.verifyTrue(isfile(f));
            writelines("kept", f);
            retune_run_histogram_rev1([], run_dir=testCase.run_dir, cpsat=testCase.c);
            testCase.verifyEqual(readlines(f, EmptyLineRule="skip"), "kept");
            retune_run_histogram_rev1([], run_dir=testCase.run_dir, cpsat=testCase.c, force=true);
            testCase.verifyGreaterThan(imfinfo(f).Width, 1000);
        end

        function readsTheGroup(testCase)
            [label, types] = split_histogram_group_rev1([], "Movable ATC = R1 | R2");
            testCase.verifyEqual(label, "Movable ATC");
            testCase.verifyEqual(types, ["R1", "R2"]);
        end

        function badInputsStop(testCase)
            for t = ["R1|R2", "=R1", "A=", "A=R1||R2", "A=B=C"]
                testCase.verifyError(@() split_histogram_group_rev1([], t), "retune:runHistogram");
            end
            testCase.verifyError(@() retune_run_histogram_rev1([], run_dir=testCase.run_dir + "x", cpsat=testCase.c), "retune:runHistogram");
        end
    end
end
