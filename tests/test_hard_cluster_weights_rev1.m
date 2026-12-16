classdef test_hard_cluster_weights_rev1 < matlab.unittest.TestCase
    %TEST_HARD_CLUSTER_WEIGHTS_REV1 Node weights that rank the hardest
    %   clusters first. A hand-made problem struct (no ghosts, so the
    %   numbers stay small):
    %     nodes 1, 2 move, candidates 2800:10:2900 MHz (band 100 MHz);
    %     node 3 is fixed at 2850 MHz.
    %     Rows: 1-2 needs 60, 1-3 needs 40, 2-3 needs 20 MHz.

    properties
        P
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make(testCase)
            c = (2800:10:2900)';
            P = struct(n_nodes=3, node_kind=["radar"; "radar"; "radar"], radar_of_node=(1:3)', ...
                fixed_freq_mhz=[NaN; NaN; 2850], moving_nodes=[1; 2]);
            P.edges = table([1; 1; 2], [2; 3; 3], [60; 40; 20], VariableNames=["node_a", "node_b", "required_mhz"]);
            P.candidates_mhz = {c; c};
            testCase.P = P;
        end
    end

    methods (Test)
        function normDeltaF(testCase)
            % Each row's separation over the band of its moving end(s):
            % 60/100, 40/100, 20/100. Node sums: 1: 1.0, 2: 0.8, 3: 0.6.
            w = hard_cluster_weights_rev1([], testCase.P, "norm_delta_f");
            testCase.verifyEqual(w, [1.0; 0.8; 0.6], "AbsTol", 1e-12);
        end

        function cliqueSpan(testCase)
            % From any node the greedy clique is {1, 2, 3}: separations 60,
            % 40, 20. Lower bound on the band it needs: max(60, (3-1) x 20)
            % = 60 MHz, over the 100 MHz band: 0.6 for every node.
            w = hard_cluster_weights_rev1([], testCase.P, "clique_span");
            testCase.verifyEqual(w, [0.6; 0.6; 0.6], "AbsTol", 1e-12);
        end

        function channelsLeft(testCase)
            % Node 1 against fixed 2850 MHz at 40 MHz: 2800, 2810, 2890,
            % 2900 left (4); its separations sum to 100: 100/(4+1) = 20.
            % Node 2 at 20 MHz: 2800-2830 and 2870-2900 left (8); sum 80:
            % 80/9. Fixed node 3: 0.
            w = hard_cluster_weights_rev1([], testCase.P, "channels_left");
            testCase.verifyEqual(w, [20; 80/9; 0], "AbsTol", 1e-12);
        end

        function smallestLast(testCase)
            % Weighted degrees 100, 80, 60: remove node 3 (60); then nodes
            % 1 and 2 both have 60: remove the first, node 1; then node 2.
            % Removal order 3, 1, 2, so weights (removal index) 2, 3, 1:
            % node 2 is the hardest core.
            w = hard_cluster_weights_rev1([], testCase.P, "smallest_last");
            testCase.verifyEqual(w, [2; 3; 1]);
        end

        function heavyComponent(testCase)
            % Rows at or above 50 MHz: only 1-2 (60), one component {1, 2}
            % whose score is that row's 60/100 = 0.6; node 3 is in no heavy
            % component: 0.
            w = hard_cluster_weights_rev1([], testCase.P, "heavy_component", threshold_mhz=50);
            testCase.verifyEqual(w, [0.6; 0.6; 0], "AbsTol", 1e-12);
        end

        function coreAndHistory(testCase)
            % core: nodes of the listed set first (1e6 + their summed
            % separation), others their summed separation: 100, 1e6 + 80, 60.
            w = hard_cluster_weights_rev1([], testCase.P, "core", core_nodes=2);
            testCase.verifyEqual(w, [100; 1e6 + 80; 60]);
            % history: the given counts.
            w = hard_cluster_weights_rev1([], testCase.P, "history", history_counts=[5; 0; 9]);
            testCase.verifyEqual(w, [5; 0; 9]);
            testCase.verifyError(@() hard_cluster_weights_rev1([], testCase.P, "other"), "retune:hardCluster");
        end
    end
end
