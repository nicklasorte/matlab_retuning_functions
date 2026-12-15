classdef test_plot_plan_histogram_rev1 < matlab.unittest.TestCase
    %TEST_PLOT_PLAN_HISTOGRAM_REV1 Histogram of the final frequency
    %   assignments, 2700-3100 MHz, in three colors (Nick, December 15,
    %   2026): red for records that stayed in 2700-2800 MHz, one color for
    %   records at or above 2800 MHz that didn't move, one for records that
    %   moved. Made-up plan files; counts worked out by hand.

    properties
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_plans(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = string(f.Folder);
            % Records today -> after step 1 -> final:
            %   A 2745 -> 2745 -> 2745   stayed below 2800
            %   B 2760 -> 2850 -> 2850   moved in step 1
            %   C 2790 -> 2790 -> 2950   moved in step 2
            %   D 2825 -> 2825 -> 2825   at or above 2800, didn't move
            %   E 2800 -> 2800 -> 2800   exactly 2800, didn't move: "above" group
            %   F 2950 -> 2950 -> 2950   a mover given its own channel: didn't move
            ids = ["A"; "B"; "C"; "D"; "E"; "F"];
            f0 = [2745; 2760; 2790; 2825; 2800; 2950];
            f1 = [2745; 2850; 2790; 2825; 2800; 2950];
            f2 = [2745; 2850; 2950; 2825; 2800; 2950];
            writetable(table(ids, f0, f1, VariableNames=["radar_id", "current_freq_mhz", "new_freq_mhz"]), ...
                fullfile(testCase.folder, "plan_step1.csv"));
            writetable(table(ids, f1, f2, VariableNames=["radar_id", "current_freq_mhz", "new_freq_mhz"]), ...
                fullfile(testCase.folder, "plan_step2.csv"));
        end
    end

    methods (Test)
        function countsByGroup(testCase)
            d = testCase.folder;
            png = fullfile(d, "hist.png");
            s = plot_plan_histogram_rev1([], fullfile(d, "plan_step1.csv"), fullfile(d, "plan_step2.csv"), png, axis_mhz=[2700 3100], split_mhz=2800);
            % Stayed below 2800: A (1). At or above 2800, didn't move: D, E,
            % F (3). Moved: B, C (2).
            testCase.verifyEqual(s.n_stayed_low, 1);
            testCase.verifyEqual(s.n_stayed_high, 3);
            testCase.verifyEqual(s.n_moved, 2);
            testCase.verifyTrue(isfile(png));
            info = imfinfo(png);
            testCase.verifyGreaterThan(info.Width, 500);
        end

        function binsAddUpAndLandRight(testCase)
            % 5 MHz bins over 2700-3100 MHz: 80 bins. A (2745) is in the bin
            % starting at 2745; C (2950) and F (2950) share the 2950 bin, one
            % moved and one not.
            d = testCase.folder;
            s = plot_plan_histogram_rev1([], fullfile(d, "plan_step1.csv"), fullfile(d, "plan_step2.csv"), fullfile(d, "h.png"), axis_mhz=[2700 3100], split_mhz=2800);
            testCase.verifyEqual(numel(s.edges_mhz), 81);
            testCase.verifyEqual(size(s.counts), [80 3]);
            testCase.verifyEqual(sum(s.counts, "all"), 6);
            k = find(s.edges_mhz == 2950);
            testCase.verifyEqual(s.counts(k, :), [0 1 1]);       % [stayed low, stayed high, moved]
            k = find(s.edges_mhz == 2745);
            testCase.verifyEqual(s.counts(k, :), [1 0 0]);
        end

        function outsideTheAxisStops(testCase)
            % A final frequency outside 2700-3100 MHz would fall off the plot.
            d = testCase.folder;
            T = readtable(fullfile(d, "plan_step2.csv"), TextType="string");
            T.new_freq_mhz(1) = 3150;
            writetable(T, fullfile(d, "plan_step2.csv"));
            testCase.verifyError(@() plot_plan_histogram_rev1([], fullfile(d, "plan_step1.csv"), ...
                fullfile(d, "plan_step2.csv"), fullfile(d, "h.png"), axis_mhz=[2700 3100], split_mhz=2800), "retune:planHistogram");
        end
    end
end
