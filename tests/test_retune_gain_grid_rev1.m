classdef test_retune_gain_grid_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_GAIN_GRID_REV1 Gain-table elevation grid from the takeoff
    %   angles of the ITM and free-space pairs inside the screen. Made-up
    %   pairs; expected grids worked out by hand.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Static)
        function p = pairs()
            % Rows 1 and 2 count (itm and free_space inside the screen).
            % Row 3 is colocated and row 4 is outside the screen: their
            % angles (5, -7, 9, -9 deg) must not widen the grid.
            p = table(["itm"; "free_space"; "colocated"; "itm"], [1; 1; 1; 0], [0.3; -0.12; 5; 9], [-0.21; 0.12; -7; -9], ...
                VariableNames=["category", "within_se", "elev_tx_deg", "elev_rx_deg"]);
        end
    end

    methods (Test)
        function padsAndSnapsOutward(testCase)
            % Angles used: 0.3, -0.12, -0.21, 0.12 deg. Padded by 0.1 deg:
            % -0.31 to 0.4 deg. Snapped to 0.25 deg steps outward:
            % 0.25*floor(-0.31/0.25) = 0.25*floor(-1.24) = -0.5 deg and
            % 0.25*ceil(0.4/0.25) = 0.25*ceil(1.6) = 0.5 deg.
            [r, g] = retune_gain_grid_rev1(test_retune_gain_grid_rev1.pairs(), 0.25, 0.1);
            testCase.verifyEqual(r, [-0.5 0.5], AbsTol=1e-12);            % by hand above
            testCase.verifyEqual(g, -0.5:0.25:0.5, AbsTol=1e-12);         % 5 points
        end

        function noPadKeepsExactMultiples(testCase)
            % Pad 0 and step 1 deg: -0.21 -> floor -> -1, 0.3 -> ceil -> 1.
            [r, g] = retune_gain_grid_rev1(test_retune_gain_grid_rev1.pairs(), 1, 0);
            testCase.verifyEqual(r, [-1 1]);                              % by hand
            testCase.verifyEqual(g, [-1 0 1]);                            % 3 points
        end

        function noPairsInsideTheScreenStops(testCase)
            % Only colocated pairs and pairs outside the screen: no angles.
            p = test_retune_gain_grid_rev1.pairs();
            p = p(3:4, :);
            testCase.verifyError(@() retune_gain_grid_rev1(p, 0.25, 0.1), "retune:gainInputs");
        end

        function badStepRejected(testCase)
            % step_deg must be above 0 (arguments block).
            testCase.verifyError(@() retune_gain_grid_rev1(test_retune_gain_grid_rev1.pairs(), 0, 0.1), ...
                "MATLAB:validators:mustBePositive");
        end
    end
end
