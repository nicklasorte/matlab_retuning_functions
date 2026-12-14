classdef test_ga_problem_fitness_rev1 < matlab.unittest.TestCase
    %TEST_GA_PROBLEM_FITNESS_REV1 GA problem setup and vectorized fitness on
    %   made-up radars. Expected values are worked out by hand in comments.
    %
    %   Laydown: radars 1 and 2 move (current 2750 and 2760 MHz); radar 3 is
    %   fixed at 2850 MHz. Candidates 2800:10:2900 MHz. Required separations
    %   (directed): 1->2 20 MHz, 2->1 30 MHz, 1->3 40 MHz, 3->2 15 MHz.

    properties
        radars
        edges
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            testCase.radars = table((1:3)', [true; true; false], [2750; 2760; 2850], ...
                {(2800:10:2900)'; (2800:10:2900)'; 2850}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            testCase.edges = table([1; 2; 1; 3], [2; 1; 3; 2], [20; 30; 40; 15], ...
                VariableNames=["tx", "rx", "required_mhz"]);
        end
    end

    methods (Test)
        function badSeparationsFailLoudly(testCase)
            % RT-05: a NaN or negative required separation is an input
            % error, not a constraint that never binds.
            e = testCase.edges;
            e.required_mhz(1) = NaN;
            testCase.verifyError(@() build_ga_problem_rev1([], testCase.radars, e), "retune:gaProblem");
            e.required_mhz(1) = -5;
            testCase.verifyError(@() build_ga_problem_rev1([], testCase.radars, e), "retune:gaProblem");
        end

        function emptyEdgesError(testCase)
            % RT-11: no edges at all is an input error with a retune: id.
            e = testCase.edges([], :);
            testCase.verifyError(@() build_ga_problem_rev1([], testCase.radars, e), "retune:gaProblem");
        end

        function repeatedCandidateErrors(testCase)
            % RT-15: a candidate listed twice (2810, 2810, 2800) would make
            % new and old selection disagree on what a duplicate plan is.
            r = testCase.radars;
            r.candidates_mhz{1} = [2810; 2810; 2800];
            testCase.verifyError(@() build_ga_problem_rev1([], r, testCase.edges), "retune:gaProblem");
        end

        function sameRadarRecordsSkipGhostCopies(testCase)
            % Radars 1 and 2 are the two records of one radar (radar_group
            % 10), both moving (current 2750 and 2760 MHz), pair offset
            % 1->2 10 MHz. Radar 3 is fixed at 2850 MHz; 1->3 40 MHz.
            % The two records switch together (Nick, December 13, 2026), so
            % no ghost copy between them: GA edges {1,2} 10, {1,3} 40 -> 2;
            % fixed list {g1,3} 40 only (no {g1,g2}).
            % Without radar_group: GA edges {1,2}, {1,3}, {g1,2}, {1,g2}
            % -> 4; fixed list {g1,3}, {g1,g2} -> 2.
            c = (2800:10:2900)';
            r = table((1:3)', [true; true; false], [2750; 2760; 2850], {c; c; 2850}, [10; 10; 30], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            e = table([1; 1], [2; 3], [10; 40], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], r, e);
            testCase.verifyEqual(height(P.edges), 2);
            testCase.verifyEqual(sort(P.edges.required_mhz)', [10 40]);
            testCase.verifyEqual(height(P.fixed_edges), 1);
            P0 = build_ga_problem_rev1([], removevars(r, "radar_group"), e);
            testCase.verifyEqual(height(P0.edges), 4);
            testCase.verifyEqual(height(P0.fixed_edges), 2);
        end

        function ghostNodesForAnyOrder(testCase)
            % 3 radars + 2 ghosts (current frequencies of the 2 movers) = 5
            % nodes; ghosts are fixed at 2750 and 2760 MHz.
            P = build_ga_problem_rev1([], testCase.radars, testCase.edges);
            testCase.verifyEqual(P.n_nodes, 5);
            testCase.verifyEqual(P.moving_nodes(:)', [1 2]);
            g = P.node_kind == "ghost";
            testCase.verifyEqual(sort(P.fixed_freq_mhz(g)), [2750; 2760]);
        end

        function edgesFoldedPerPair(testCase)
            % Per unordered node pair the GA needs max of both directions:
            % {1,2}: max(20, 30) = 30. {1,3}: 40. {2,3}: 15. Ghost copies:
            % each edge touching mover 1 is repeated with ghost 1 in its
            % place (except 1 with its own ghost): {g1,2} 30, {g1,3} 40;
            % for mover 2: {1,g2} 30, {g2,3} 15. Ghost-ghost {g1,g2} and
            % fixed-only pairs ({g1,3}, {g2,3}) can't change, so they go to
            % the fixed list, not the GA edges. GA edges: {1,2} 30, {1,3} 40,
            % {2,3} 15, {g1,2} 30, {1,g2} 30 -> 5 edges.
            P = build_ga_problem_rev1([], testCase.radars, testCase.edges);
            testCase.verifyEqual(height(P.edges), 5);
            testCase.verifyEqual(sort(P.edges.required_mhz)', [15 30 30 30 40]);
            testCase.verifyEqual(height(P.fixed_edges), 3);
            testCase.verifyFalse(any(P.edges.node_a == P.edges.node_b));
        end

        function fitnessCountsNodesWithoutConflict(testCase)
            % Plan A: radar 1 = 2900, radar 2 = 2800 MHz.
            %   {1,2} |2900-2800| = 100 >= 30 ok; {1,3} |2900-2850| = 50 >= 40
            %   ok; {2,3} |2800-2850| = 50 >= 15 ok; {g1=2750,2=2800} 50 >= 30
            %   ok; {1=2900,g2=2760} 140 ok -> both movers clean: fitness 2.
            % Plan B: radar 1 = 2830, radar 2 = 2800 MHz.
            %   {1,2} 30 >= 30 ok; {1,3} |2830-2850| = 20 < 40 conflict
            %   (radar 1); {g1,2} 50 ok; {1,g2} 70 ok -> radar 1 has a
            %   conflict: fitness 1.
            P = build_ga_problem_rev1([], testCase.radars, testCase.edges);
            c = P.candidates_mhz;
            pop = [find(c{1} == 2900), find(c{2} == 2800); find(c{1} == 2830), find(c{2} == 2800)];
            [fit, n_conf] = ga_fitness_rev1([], P, pop);
            testCase.verifyEqual(fit, [2; 1]);
            testCase.verifyEqual(n_conf, [0 0; 1 0]);
        end

        function separationExactlyEqualIsAllowed(testCase)
            % |f_i - f_j| = required counts as clear (>=), as in the plan.
            P = build_ga_problem_rev1([], testCase.radars, testCase.edges);
            c = P.candidates_mhz;
            pop = [find(c{1} == 2890), find(c{2} == 2860)];   % {1,2} 30 = 30; {1,3} 40 = 40; {2,3} 10 < 15 -> radar 2 conflict
            [fit, n_conf] = ga_fitness_rev1([], P, pop);
            testCase.verifyEqual(n_conf, [0 1]);
            testCase.verifyEqual(fit, 1);
        end

        function ghostConflictCounts(testCase)
            % Radar 2 moved to 2770 MHz while radar 1's old frequency
            % (ghost, 2750) still runs: |2770 - 2750| = 20 < 30 -> radar 2
            % conflicts through the ghost even though radar 1 moved away.
            P = build_ga_problem_rev1([], testCase.radars, testCase.edges);
            P.candidates_mhz{2} = [P.candidates_mhz{2}; 2770];
            pop = [find(P.candidates_mhz{1} == 2900), numel(P.candidates_mhz{2})];
            [~, n_conf] = ga_fitness_rev1([], P, pop);
            testCase.verifyEqual(n_conf(2), 1);
        end

        function preExistingFixedConflictsReported(testCase)
            % Fixed-only pairs are today's plan and can't change: they are
            % reported, not counted in fitness. Baseline: ghost 1 (2750) and
            % ghost 2 (2760) need 30 MHz but are 10 apart -> 1 conflict;
            % ghost 1 vs radar 3 (2850): 100 >= 40 ok; ghost 2 vs radar 3:
            % 90 >= 15 ok. With radar 3 fixed at 2770: ghost 1 vs 3 = 20 < 40
            % and ghost 2 vs 3 = 10 < 15 -> 3 conflicts.
            P = build_ga_problem_rev1([], testCase.radars, testCase.edges);
            testCase.verifyEqual(P.n_fixed_conflicts, 1);
            r = testCase.radars;
            r.current_freq_mhz(3) = 2770;
            r.candidates_mhz{3} = 2770;
            P = build_ga_problem_rev1([], r, testCase.edges);
            testCase.verifyEqual(P.n_fixed_conflicts, 3);
        end

        function badInputsError(testCase)
            e = testCase.edges;
            e.tx(1) = 9;
            testCase.verifyError(@() build_ga_problem_rev1([], testCase.radars, e), "retune:gaProblem");
            r = testCase.radars;
            r.candidates_mhz{3} = [2850; 2860];     % a fixed radar must have one candidate: its frequency
            testCase.verifyError(@() build_ga_problem_rev1([], r, testCase.edges), "retune:gaProblem");
        end
    end
end
