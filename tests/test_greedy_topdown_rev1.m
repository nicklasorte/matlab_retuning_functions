classdef test_greedy_topdown_rev1 < matlab.unittest.TestCase
    %TEST_GREEDY_TOPDOWN_REV1 Top-down first fit (Nick, December 15, 2026):
    %   each mover in node order takes its highest candidate that clears
    %   every row to a node that already has a frequency; none clears ->
    %   its whole radar stays on its current frequencies. Made-up radars.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function [P, w] = two_movers()
            radars = table(["A"; "B"], [true; true], [2860; 2750], {2900; 2870}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table("A", "B", 20, VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            w = zeros(P.n_nodes, 1);
            w(1) = 2; w(2) = 1;                         % A before B
        end
    end

    methods (Test)
        function handExample(testCase)
            % F fixed at 2895. A (today 2750) first, then B (today 2760);
            % both list 2900, 2890, 2880. Rows A-F 10, B-F 20, A-B 15.
            % A: 2900 (5 from F < 10) no; 2890 (5) no; 2880 (15 >= 10;
            %    120 from B's current >= 15) yes -> 2880.
            % B: 2900 (5 < 20) no; 2890 (5) no; 2880 (15 < 20) no -> kept
            %    at 2760. B at 2760 next to A's ghost at 2750 (10 < 15) is
            %    today's pair, pre-existing: not a plan conflict.
            radars = table(["A"; "B"; "F"], [true; true; false], [2750; 2760; 2895], ...
                {[2900; 2890; 2880]; [2900; 2890; 2880]; 2895}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table(["A"; "B"; "A"], ["F"; "F"; "B"], [10; 20; 15], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            w = zeros(P.n_nodes, 1);
            w(1) = 2; w(2) = 1;                         % A before B
            S = greedy_topdown_rev1([], P, weight="custom", node_weight=w);
            testCase.verifyEqual(S.plan_mhz(:), [2880; 2760]);
            testCase.verifyEqual(S.kept_cols(:), 2);
            testCase.verifyEqual(S.n_conflicts, 0);
            testCase.verifyEqual(S.status, "solved");
        end

        function wholeRadarStays(testCase)
            % One radar, records C (today 2710) and D (today 2740), group 1,
            % both list 2900, 2850; pair row C-D 30. G fixed at 2900, row
            % D-G 60. C first takes 2900 (60 from D's current... no row
            % C-G). D: 2900 (0 < 60) no; 2850 (50 < 60) no -> the radar
            % stays: C back to 2710, D 2740.
            radars = table(["C"; "D"; "G"], [true; true; false], [2710; 2740; 2900], ...
                {[2900; 2850]; [2900; 2850]; 2900}, [1; 1; 2], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            E = table(["C"; "D"], ["D"; "G"], [30; 60], VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            w = zeros(P.n_nodes, 1);
            w(1) = 2; w(2) = 1;                         % C before D
            S = greedy_topdown_rev1([], P, weight="custom", node_weight=w);
            testCase.verifyEqual(S.plan_mhz(:), [2710; 2740]);
            testCase.verifyEqual(sort(S.kept_cols(:)), [1; 2]);
            testCase.verifyEqual(S.n_conflicts, 0);
        end

        function neverLeavesConflicts(testCase)
            % Random made-up problems: whatever is kept, no conflict is left
            % (rows checked against the full plan with ga_first_conflict_rev1
            % logic reproduced here). 10 problems, 12 movers, 3 fixed.
            rs = RandStream("mrg32k3a", Seed=7);
            for t = 1:10
                n = 15;
                ids = "R" + (1:n)';
                mv = [true(12, 1); false(3, 1)];
                cur = 2700 + randi(rs, 99, n, 1);
                cur(~mv) = 2800 + randi(rs, 100, 3, 1);
                cand = repmat({(2900:-1:2800)'}, n, 1);
                cand(~mv) = num2cell(cur(~mv));
                radars = table(ids, mv, cur, cand, VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
                pr = nchoosek(1:n, 2);
                pr = pr(rand(rs, size(pr, 1), 1) < 0.3, :);
                E = table(ids(pr(:, 1)), ids(pr(:, 2)), randi(rs, 60, size(pr, 1), 1), VariableNames=["tx", "rx", "required_mhz"]);
                P = build_ga_problem_rev1([], radars, E);
                S = greedy_topdown_rev1([], P);
                f = P.fixed_freq_mhz;
                f(P.moving_nodes) = S.plan_mhz;
                today = P.fixed_freq_mhz;
                today(P.moving_nodes) = cur(P.radar_of_node(P.moving_nodes));
                pre = f(P.edges.node_a) == today(P.edges.node_a) & f(P.edges.node_b) == today(P.edges.node_b);
                bad = abs(f(P.edges.node_a) - f(P.edges.node_b)) < P.edges.required_mhz & ~pre;
                testCase.verifyFalse(any(bad), sprintf("problem %d", t));
                testCase.verifyEqual(S.n_conflicts, 0);
            end
        end

        function moverWithNoRowsGetsTop(testCase)
            % C has no row at all, so the node order may skip it; it still
            % moves, to its highest candidate (2950). A and B as in
            % topCandidateWhenFree: 2900 and 2890.
            radars = table(["A"; "B"; "C"], [true; true; true], [2750; 2760; 2770], ...
                {[2900; 2850]; [2890; 2800]; [2950; 2940]}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table("A", "B", 1, VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            S = greedy_topdown_rev1([], P);
            testCase.verifyEqual(S.plan_mhz(:), [2900; 2890; 2950]);
            testCase.verifyFalse(any(isnan(S.plan_mhz)));
        end

        function sequencedFreesTheBlockersChannel(testCase)
            % A today 2860, only 2900; B today 2750, only 2870; row A-B 20.
            % Any order: B at 2870 is 10 from A's current 2860 (< 20), so B
            % stays. Sequenced, A first: A 2900 (150 from B's 2750), then
            % A's old 2860 is gone; B 2870 is 30 from A's 2900 (>= 20).
            % Expected: plan [2900; 2870], switch order A then B.
            [P, w] = test_greedy_topdown_rev1.two_movers();
            S0 = greedy_topdown_rev1([], P, weight="custom", node_weight=w);
            testCase.verifyEqual(S0.plan_mhz(:), [2900; 2750]);
            S = greedy_topdown_rev1([], P, weight="custom", node_weight=w, switch_order="sequenced");
            testCase.verifyEqual(S.plan_mhz(:), [2900; 2870]);
            testCase.verifyEqual(S.switch_order(:), [1; 2]);
            testCase.verifyEmpty(S.kept_cols);
            testCase.verifyEqual(S.n_conflicts, 0);
        end

        function sequencedOrderMatters(testCase)
            % Same radars, B first: B at 2870 is 10 from A's current 2860,
            % so B stays; A then moves to 2900. Expected plan [2900; 2750],
            % B kept, switch order A only.
            [P, ~] = test_greedy_topdown_rev1.two_movers();
            w = zeros(P.n_nodes, 1);
            w(2) = 2; w(1) = 1;
            S = greedy_topdown_rev1([], P, weight="custom", node_weight=w, switch_order="sequenced");
            testCase.verifyEqual(S.plan_mhz(:), [2900; 2750]);
            testCase.verifyEqual(S.kept_cols(:), 2);
            testCase.verifyEqual(S.switch_order(:), 1);
        end

        function sequencedStepOneFirst(testCase)
            % N (step 1) today 2860, only 2950; A (step 2) today 2750, only
            % 2870; row N-A 20. A has the higher weight, but step 1 switches
            % first: N 2950 (200 from A's 2750), then A 2870 (80 from N's
            % 2950). Expected plan [2950; 2870], switch order N, A.
            radars = table(["N"; "A"], [true; true], [2860; 2750], {2950; 2870}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table("N", "A", 20, VariableNames=["tx", "rx", "required_mhz"]);
            P = build_staged_problem_rev1([], radars, E, [1; 2]);
            w = zeros(P.n_nodes, 1);
            w(2) = 5; w(1) = 1;
            S = greedy_topdown_rev1([], P, weight="custom", node_weight=w, switch_order="sequenced");
            testCase.verifyEqual(S.plan_mhz(:), [2950; 2870]);
            testCase.verifyEqual(S.switch_order(:), [1; 2]);
        end

        function sequencedPlansAreValid(testCase)
            % Random made-up problems: replay the switch order and check
            % every switch (new against later radars' current, new against
            % every placed new, fixed radars), plus no pair in conflict at
            % the end except today's pairs.
            rs = RandStream("mrg32k3a", Seed=11);
            for t = 1:10
                n = 15;
                ids = "R" + (1:n)';
                mv = [true(12, 1); false(3, 1)];
                cur = 2700 + randi(rs, 199, n, 1);
                cand = repmat({(2900:-1:2800)'}, n, 1);
                cand(~mv) = num2cell(cur(~mv));
                radars = table(ids, mv, cur, cand, VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
                pr = nchoosek(1:n, 2);
                pr = pr(rand(rs, size(pr, 1), 1) < 0.3, :);
                req = randi(rs, 60, size(pr, 1), 1);
                E = table(ids(pr(:, 1)), ids(pr(:, 2)), req, VariableNames=["tx", "rx", "required_mhz"]);
                P = build_ga_problem_rev1([], radars, E);
                S = greedy_topdown_rev1([], P, switch_order="sequenced");
                newf = cur;
                newf(P.radar_of_node(P.moving_nodes)) = S.plan_mhz;
                movedr = false(n, 1);
                movedr(P.radar_of_node(P.moving_nodes(S.switch_order))) = true;
                seq = zeros(n, 1);
                seq(P.radar_of_node(P.moving_nodes(S.switch_order))) = 1:numel(S.switch_order);
                for k = 1:size(pr, 1)
                    i = pr(k, 1); j = pr(k, 2); r = req(k);
                    if movedr(i) && movedr(j)
                        testCase.verifyGreaterThanOrEqual(abs(newf(i) - newf(j)), r);
                        later = j; earlier = i;
                        if seq(i) > seq(j), later = i; earlier = j; end
                        testCase.verifyGreaterThanOrEqual(abs(newf(earlier) - cur(later)), r, sprintf("problem %d pair %d", t, k));
                    elseif movedr(i)
                        testCase.verifyGreaterThanOrEqual(abs(newf(i) - cur(j)), r, sprintf("problem %d pair %d", t, k));
                    elseif movedr(j)
                        testCase.verifyGreaterThanOrEqual(abs(newf(j) - cur(i)), r, sprintf("problem %d pair %d", t, k));
                    end
                end
            end
        end

        function topCandidateWhenFree(testCase)
            % One 1 MHz row: A takes 2900; B's 2890 is 10 MHz away (>= 1),
            % so each takes its first (highest) candidate.
            radars = table(["A"; "B"], [true; true], [2750; 2760], {[2900; 2850]; [2890; 2800]}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            E = table("A", "B", 1, VariableNames=["tx", "rx", "required_mhz"]);
            P = build_ga_problem_rev1([], radars, E);
            S = greedy_topdown_rev1([], P);
            testCase.verifyEqual(S.plan_mhz(:), [2900; 2890]);
            testCase.verifyEmpty(S.kept_cols);
        end
    end
end
