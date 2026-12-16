classdef test_ga_order_seed_select_rev1 < matlab.unittest.TestCase
    %TEST_GA_ORDER_SEED_SELECT_REV1 Node order and check groups
    %   (ga_order_rev1), top-half seeding (ga_seed_rev1), and selection
    %   (ga_select_rev1). Expected values worked out by hand.
    %
    %   Laydown (made up):
    %     radar 1  mover, current 2750, candidates 2800, 2810, 2820 MHz
    %     radar 2  mover, current 2760, same candidates
    %     radar 3  mover, current 2770, same candidates, no edges
    %     radar 4  fixed at 2850; radar 5 at 2860; radar 6 at 2870
    %   Directed rows: 1->2 20, 2->1 30, 1->4 40, 4->2 15, 5->6 25 MHz.
    %   Names (M mover, F fixed, G ghost, then the radar row): GA rows
    %   {M1,M2} 30, {M1,F4} 40, {M2,F4} 15, {G1,M2} 30, {M1,G2} 30.
    %   Degree counts the node itself: M1 4, M2 4, F4 3, G1 2, G2 2. Ties
    %   keep alphabetical name order, so the order is M0001, M0002, F0004,
    %   G0001, G0002.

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
        function make_problem(testCase)
            c = (2800:10:2820)';
            radars = table((1:6)', [true; true; true; false; false; false], ...
                [2750; 2760; 2770; 2850; 2860; 2870], {c; c; c; 2850; 2860; 2870}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            edges = table([1; 2; 1; 4; 5], [2; 1; 4; 2; 6], [20; 30; 40; 15; 25], ...
                VariableNames=["tx", "rx", "required_mhz"]);
            testCase.P = build_ga_problem_rev1([], radars, edges);
        end
    end

    methods (Test)
        function orderAndNames(testCase)
            O = ga_order_rev1([], testCase.P);
            testCase.verifyEqual(O.name, ["M0001"; "M0002"; "F0004"; "G0001"; "G0002"]);
            testCase.verifyEqual(O.n, 5);
            testCase.verifyEqual(O.pos(O.order), (1:5)');
        end

        function sumDeltaFWeightChangesOrder(testCase)
            % weight "sum_delta_f": each node's weight is the sum of its
            % required separations (larger direction) to every neighbor,
            % the summed weight of the old link_weight_rev3. Laydown with no
            % mover-to-mover edge (so no ghost edges): movers 1, 2; fixed 3
            % at 2850, 4 at 2860; rows 1->3 90, 2->3 10, 2->4 10 MHz.
            %   links (degree + 1): M0001 2, M0002 3, F0003 3, F0004 2
            %     -> F0003, M0002 (tie, alphabetical), F0004, M0001
            %   sum_delta_f: M0001 90, M0002 20, F0003 100, F0004 10
            %     -> F0003, M0001, M0002, F0004
            c = (2800:10:2820)';
            radars = table((1:4)', [true; true; false; false], [2750; 2760; 2850; 2860], ...
                {c; c; 2850; 2860}, VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            edges = table([1; 2; 2], [3; 3; 4], [90; 10; 10], VariableNames=["tx", "rx", "required_mhz"]);
            P2 = build_ga_problem_rev1([], radars, edges);
            O = ga_order_rev1([], P2);
            testCase.verifyEqual(O.name, ["F0003"; "M0002"; "F0004"; "M0001"]);
            Os = ga_order_rev1([], P2, weight="sum_delta_f");
            testCase.verifyEqual(Os.name, ["F0003"; "M0001"; "M0002"; "F0004"]);
            testCase.verifyEqual(Os.weight, [100; 90; 20; 10]);
            testCase.verifyEqual(O.weight, [3; 3; 2; 2]);
            testCase.verifyError(@() ga_order_rev1([], P2, weight="other"), "retune:gaOrder");
            % weight "pair_delta_f" (weight_idx_cut_deltaF_node_add_rev5):
            % pairs from the largest separation down; each pair's nodes
            % join the order (alphabetical within one separation) the first
            % time they appear. 90 MHz: F0003, M0001; 10 MHz: F0003 (in),
            % F0004, M0002. Weight is the node's largest pair separation.
            Op = ga_order_rev1([], P2, weight="pair_delta_f");
            testCase.verifyEqual(Op.name, ["F0003"; "M0001"; "F0004"; "M0002"]);
            testCase.verifyEqual(Op.weight, [90; 90; 10; 10]);
        end

        function checkGroupsInOldOrder(testCase)
            % Each pair sits in the group of its earlier node, sorted by
            % the later node's position. Group 1 (M0001): M0002 (2),
            % F0004 (3), G0002 (5). Group 2 (M0002): F0004 (3), G0001 (4).
            % Column 1 (v): the mover when one end moves; both move: the
            % earlier node. Rows in order:
            %   M0001-M0002 30 (v M0001), M0001-F0004 40 (v M0001),
            %   M0001-G0002 30 (v M0001), M0002-F0004 15 (v M0002),
            %   M0002-G0001 30 (v M0002)
            % first, second, and v are node numbers from
            % build_ga_problem_rev1: radars 1-6, then ghosts of movers 1, 2,
            % 3 as nodes 7, 8, 9. So M0002 = 2, F0004 = 4, G0001 = 7,
            % G0002 = 8.
            O = ga_order_rev1([], testCase.P);
            testCase.verifyEqual(O.grp_end - O.grp_start + 1, [3; 2; 0; 0; 0]);
            testCase.verifyEqual(O.first, [1; 1; 1; 2; 2]);
            testCase.verifyEqual(O.second, [2; 4; 8; 4; 7]);
            testCase.verifyEqual(O.pos(O.second), [2; 3; 5; 3; 4]);
            testCase.verifyEqual(O.req, [30; 40; 30; 15; 30]);
            testCase.verifyEqual(O.v, [1; 1; 1; 2; 2]);
        end

        function orderPinsRowsAndColumnOne(testCase)
            % Laydown chosen so edge input order differs from the
            % old check order and a mover sits second in a pair.
            % Radar 1 fixed 2850, radars 2 and 3 move (2750, 2760; cand
            % 2800:10:2900), radar 4 fixed 2870. Rows 1->2 10, 1->3 20,
            % 4->3 30. GA edges {1,2} 10, {1,3} 20, {3,4} 30 (ghost copies
            % are fixed-only). Degree + 1: F1 3, M2 2, M3 3, F4 2.
            % Alphabetical F0001, F0004, M0002, M0003; stable by degree:
            % F0001, M0003, F0004, M0002 (positions 1-4).
            % Check order by (first, second) positions: {1,3} (1,2),
            % {1,2} (1,4), {3,4} (2,3) -> first [1;1;3], second [3;2;4],
            % req [20;10;30]. Column 1 is the mover: v [3;2;3].
            % Group sizes [2;1;0;0].
            c = (2800:10:2900)';
            radars = table((1:4)', [false; true; true; false], [2850; 2750; 2760; 2870], {2850; c; c; 2870}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            edges = table([1; 1; 4], [2; 3; 3], [10; 20; 30], VariableNames=["tx", "rx", "required_mhz"]);
            O = ga_order_rev1([], build_ga_problem_rev1([], radars, edges));
            testCase.verifyEqual(O.name, ["F0001"; "M0003"; "F0004"; "M0002"]);
            testCase.verifyEqual(O.first, [1; 1; 3]);
            testCase.verifyEqual(O.second, [3; 2; 4]);
            testCase.verifyEqual(O.req, [20; 10; 30]);
            testCase.verifyEqual(O.v, [3; 2; 3]);
            testCase.verifyEqual(O.grp_end - O.grp_start + 1, [2; 1; 0; 0]);
        end

        function candidatesHighToLow(testCase)
            % Movers: 2820, 2810, 2800. Fixed radar and ghosts: one value.
            O = ga_order_rev1([], testCase.P);
            testCase.verifyEqual(O.cand{1}, [2820; 2810; 2800]);
            testCase.verifyEqual(O.cand{3}, 2850);
            testCase.verifyEqual(O.cand{4}, 2750);
            testCase.verifyEqual(O.cand{5}, 2760);
        end

        function seedTopHalf(testCase)
            % Top half of 3 candidates is ceil(3/2) = 2: indexes 1 or 2
            % (2820 or 2810 MHz). One candidate: always index 1.
            O = ga_order_rev1([], testCase.P);
            s = RandStream("mrg32k3a", Seed=5);
            pop = ga_seed_rev1([], O, 50, s);
            testCase.verifyEqual(size(pop), [50 5]);
            testCase.verifyTrue(all(ismember(pop(:, 1:2), [1 2]), "all"));
            testCase.verifyTrue(all(pop(:, 3:5) == 1, "all"));
            testCase.verifyTrue(any(pop(:, 1) == 1) && any(pop(:, 1) == 2));   % both halves drawn in 50 tries
            pop2 = ga_seed_rev1([], O, 50, RandStream("mrg32k3a", Seed=5));
            testCase.verifyEqual(pop2, pop);
        end

        function selectDedupThenSort(testCase)
            % Rows: r1 [1 2], r2 [1 1], r3 [1 2] (duplicate of r1), r4 [2 2].
            % lead [1 0 1 1], fitness [1 0 1 2]. Unique keeps r1, r2, r4 in
            % order; sort by lead (descending), then fitness (descending),
            % stable: r4 (1, 2), r1 (1, 1), r2 (0, 0) -> [4 1 2].
            pop = [1 2; 1 1; 1 2; 2 2];
            keep = ga_select_rev1([], pop, [1; 0; 1; 1], [1; 0; 1; 2]);
            testCase.verifyEqual(keep, [4; 1; 2]);
        end

        function selectStableOnTies(testCase)
            % Equal lead and fitness keep their input order.
            pop = [1 1; 2 1; 1 2];
            keep = ga_select_rev1([], pop, [2; 2; 2], [2; 2; 2]);
            testCase.verifyEqual(keep, [1; 2; 3]);
        end
    end
end
