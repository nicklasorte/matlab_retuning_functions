classdef test_plot_plan_bands_rev1 < matlab.unittest.TestCase
    %TEST_PLOT_PLAN_BANDS_REV1 The standard histogram: today and after, with
    %   the two key numbers. Made-up plans; counts worked out by hand.

    properties
        folder
        args = {"clear_mhz", [2700 2800], "near_mhz", 2810, "top_mhz", 3000, "axis_mhz", [2700 3100], "atc_family", "ATC", "nexrad_family", "NEXRAD"}
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            testCase.folder = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function f = plan(testCase, rows)
            % rows: id, group, family, type, today, new, released
            T = cell2table(rows, VariableNames=["radar_id", "radar_group", "family", "radar_type", "current_freq_mhz", "new_freq_mhz", "released"]);
            f = fullfile(testCase.folder, "plan.csv");
            writetable(T, f);
        end
    end

    methods (Test)
        function clearedPlan(testCase)
            % A 2705 -> 2802 (near), B 2799 -> 2809 (near), C 2720 -> 2810
            % (not near), T 2800 -> 2890, N 2700 -> 3000 (not above), M 2850
            % -> 3001 (above). Nothing ends below 2800.
            f = testCase.plan({"A", 1, "ATC", "R1", 2705, 2802, 0; "B", 2, "ATC", "R1", 2799, 2809, 0; "C", 3, "ATC", "R1", 2720, 2810, 0
                "T", 4, "ATC", "R2", 2800, 2890, 0; "N", 5, "NEXRAD", "W", 2700, 3000, 0; "M", 6, "NEXRAD", "W", 2850, 3001, 0});
            png = fullfile(testCase.folder, "h.png");
            s = plot_plan_bands_rev1([], f, png, testCase.args{:}, split_types="R2", split_label="Movable ATC", name="Case 1");
            testCase.verifyEqual([s.atc_left, s.nexrad_left, s.atc_near, s.nexrad_over], [0 0 2 1]);
            testCase.verifyEqual(s.headline, "2 ATC below 2810 MHz, 1 NEXRAD above 3000 MHz");
            testCase.verifyEqual(s.could_keep_two, 0);
            testCase.verifyEqual(size(s.after), [40 3]);                % 400 MHz in 10 MHz bins
            testCase.verifyEqual(sum(s.today, 1), [3 1 2]);
            testCase.verifyEqual(s.after(s.edges_mhz(1:end-1) == 2800, :), [2 0 0]);
            testCase.verifyEqual(s.after(s.edges_mhz(1:end-1) == 2890, :), [0 1 0]);
            testCase.verifyEqual(s.after(s.edges_mhz(1:end-1) == 3000, :), [0 0 2]);
            testCase.verifyEqual(s.today(s.edges_mhz(1:end-1) == 2800, :), [0 1 0]);    % 2800 is outside the band to clear
            info = imfinfo(png);
            testCase.verifyGreaterThan(info.Width, 1000);
        end

        function radarsLeftAndTwoFrequencies(testCase)
            % Radar 1 keeps 2805 and 2880: 2 bars, 1 radar near the edge.
            % Radar 2 releases 2750 (drawn today only) and keeps 2890.
            % Radar 3 stays at 2715 with no new frequency (blank). N stays at 2790.
            f = testCase.plan({"A1", 1, "ATC", "R1", 2710, 2805, 0; "A2", 1, "ATC", "R1", 2760, 2880, 0; "B1", 2, "ATC", "R1", 2720, 2890, 0
                "B2", 2, "ATC", "R1", 2750, NaN, 1; "C1", 3, "ATC", "R1", 2715, NaN, 0; "N", 4, "NEXRAD", "W", 2790, 2790, 0});
            s = plot_plan_bands_rev1([], f, fullfile(testCase.folder, "h.png"), testCase.args{:});
            testCase.verifyEqual([s.atc_left, s.nexrad_left, s.atc_near, s.nexrad_over], [1 1 1 0]);
            testCase.verifyEqual(s.headline, "1 ATC stay in 2700-2800 MHz, 1 more below 2810; 0 NEXRAD above 3000 MHz; 1 ATC without a second frequency");
            testCase.verifyEqual([s.could_keep_two, s.without_two], [2 1]);        % radars 1 and 2 could; 2 ends with one
            testCase.verifyEqual([sum(s.today, "all"), sum(s.after, "all")], [6 5]);
        end

        function badInputsStop(testCase)
            ok = {"A", 1, "ATC", "R1", 2705, 2802, 0};
            png = fullfile(testCase.folder, "h.png");
            run = @(rows, varargin) plot_plan_bands_rev1([], testCase.plan(rows), png, varargin{:});
            testCase.verifyError(@() run(ok, testCase.args{1:end-2}), "retune:planBands");                                  % no nexrad_family
            testCase.verifyError(@() run({"A", 1, "SHIP", "R1", 2705, 2802, 0}, testCase.args{:}), "retune:planBands");     % unknown family
            testCase.verifyError(@() run({"A", 1, "ATC", "R1", 2705, 3100, 0}, testCase.args{:}), "retune:planBands");      % off the axis
            testCase.verifyFalse(isfile(png));
        end
    end
end
