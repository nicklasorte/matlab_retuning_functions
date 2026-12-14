classdef test_mover_feasibility_rev1 < matlab.unittest.TestCase
    %TEST_MOVER_FEASIBILITY_REV1 Per-mover feasibility against radars that
    %   don't move (check_mover_feasibility_rev1), and keeping blocked
    %   radars fixed (exempt_infeasible_movers_rev1). Made-up laydown:
    %
    %     radar 1  mover, current 2750, candidates 2800:10:2900 (11)
    %     radar 2  fixed at 2934
    %     radar 3  mover, current 2760, same candidates
    %     radar 4  fixed at 2850
    %   Rows: 1->2 217 MHz, 3->4 30 MHz.
    %
    %   Radar 1: |c - 2934| >= 217 needs c <= 2717; no candidate does it,
    %   so 0 feasible; tightest constraint 217 MHz against radar 2.
    %   Radar 3: |c - 2850| >= 30 keeps 2800, 2810, 2820, 2880, 2890, 2900,
    %   so 6 feasible; tightest 30 MHz against radar 4.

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
            c = (2800:10:2900)';
            testCase.radars = table((1:4)', [true; false; true; false], [2750; 2934; 2760; 2850], {c; 2934; c; 2850}, ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz"]);
            testCase.edges = table([1; 3], [2; 4], [217; 30], VariableNames=["tx", "rx", "required_mhz"]);
        end
    end

    methods (Test)
        function countsFeasibleCandidates(testCase)
            P = build_ga_problem_rev1([], testCase.radars, testCase.edges);
            F = check_mover_feasibility_rev1([], P);
            testCase.verifyEqual(F.radar_id, [1; 3]);
            testCase.verifyEqual(F.n_candidates, [11; 11]);
            testCase.verifyEqual(F.n_feasible, [0; 6]);
            testCase.verifyEqual(F.tightest_required_mhz, [217; 30]);
            testCase.verifyEqual(F.tightest_against, [2; 4]);
        end

        function ghostConstraintsCount(testCase)
            % Radar 3's current 2760 MHz is a ghost that radar 1 must clear
            % when both move: add 1->3 100 MHz. Radar 1's candidates need
            % |c - 2760| >= 100, so c >= 2860, and the 217 MHz row still
            % blocks them all; radar 3 must clear radar 1's ghost at 2750
            % by 100: c >= 2850 -> with |c - 2850| >= 30: 2880, 2890, 2900
            % -> 3 feasible.
            e = [testCase.edges; table(1, 3, 100, VariableNames=["tx", "rx", "required_mhz"])];
            F = check_mover_feasibility_rev1([], build_ga_problem_rev1([], testCase.radars, e));
            testCase.verifyEqual(F.n_feasible, [0; 3]);
        end

        function exemptKeepsWholeRadarFixed(testCase)
            % Add radar 5, the second record of radar 1's radar (radar_group
            % 1), moving from 2850 MHz. Radar 1 is blocked, so both of its
            % records stay fixed; radar 3 still moves.
            r = testCase.radars;
            r(5, :) = {5, true, 2850, {(2800:10:2900)'}};
            r.radar_group = [1; 2; 3; 4; 1];
            e = [testCase.edges; table(1, 5, 30, VariableNames=["tx", "rx", "required_mhz"])];
            [r2, ex] = exempt_infeasible_movers_rev1([], r, e);
            testCase.verifyEqual(r2.moving, [false; false; true; false; false]);
            testCase.verifyEqual(r2.candidates_mhz{1}, 2750);
            testCase.verifyEqual(r2.candidates_mhz{5}, 2850);
            testCase.verifyEqual(sort(ex.radar_id), [1; 5]);
            testCase.verifyEqual(ex.round, [1; 1]);
            F = check_mover_feasibility_rev1([], build_ga_problem_rev1([], r2, e));
            testCase.verifyTrue(all(F.n_feasible > 0));
        end

        function nothingToExempt(testCase)
            % Drop the 217 MHz row: every mover has a channel; nothing changes.
            e = testCase.edges(2, :);
            [r2, ex] = exempt_infeasible_movers_rev1([], testCase.radars, e);
            testCase.verifyEqual(r2.moving, testCase.radars.moving);
            testCase.verifyEqual(height(ex), 0);
        end

        function pairOffsetCannotFit(testCase)
            % Pair check (Nick, December 14, 2026). Radar 7 has two
            % records, 71 and 72 (radar_group 7), both moving, candidates
            % 2800:2840. Fixed radar 9 at 2860 needs 40 MHz from each, so
            % each record keeps 2800-2820 (21 channels). The records need
            % 30 MHz between them; the widest gap in 2800-2820 is 20 MHz,
            % so no pair fits: both records 0 feasible, pair_blocked true,
            % tightest constraint the 30 MHz pair offset against the
            % other record.
            [R, E] = test_mover_feasibility_rev1.pair_laydown(30);
            F = check_mover_feasibility_rev1([], build_ga_problem_rev1([], R, E));
            testCase.verifyEqual(F.radar_id, [71; 72]);
            testCase.verifyEqual(F.n_feasible, [0; 0]);
            testCase.verifyEqual(F.pair_blocked, [true; true]);
            testCase.verifyEqual(F.tightest_required_mhz, [30; 30]);
            testCase.verifyEqual(F.tightest_against, [72; 71]);
            testCase.verifyEqual(F.tightest_kind, ["pair"; "pair"]);
        end

        function pairOffsetFits(testCase)
            % Same laydown with a 15 MHz pair offset: 2800 and 2815 fit,
            % so each record keeps its 21 channels and the pair isn't
            % blocked; tightest stays the 40 MHz against radar 9.
            [R, E] = test_mover_feasibility_rev1.pair_laydown(15);
            F = check_mover_feasibility_rev1([], build_ga_problem_rev1([], R, E));
            testCase.verifyEqual(F.n_feasible, [21; 21]);
            testCase.verifyEqual(F.pair_blocked, [false; false]);
            testCase.verifyEqual(F.tightest_required_mhz, [40; 40]);
        end

        function recordBlockedAloneKeepsItsReason(testCase)
            % Fixed radar 8 at 2830 needs 50 MHz from record 71, which
            % blocks all of 2800-2840 for it (0 feasible on its own). The
            % pair check doesn't replace that reason: 71 keeps 50 MHz
            % against radar 8, kind "radar", and pair_blocked stays false.
            % Record 72 keeps 2800-2820 (21) against radar 9 at 40 MHz.
            [R, E] = test_mover_feasibility_rev1.pair_laydown(30);
            R = [R; table(8, false, 2830, {2830}, 8, VariableNames=R.Properties.VariableNames)];
            E = [E; table(71, 8, 50, VariableNames=E.Properties.VariableNames)];
            F = check_mover_feasibility_rev1([], build_ga_problem_rev1([], R, E));
            testCase.verifyEqual(F.n_feasible, [0; 21]);
            testCase.verifyEqual(F.pair_blocked, [false; false]);
            testCase.verifyEqual(F.tightest_required_mhz, [50; 40]);
            testCase.verifyEqual(F.tightest_against, [8; 9]);
            testCase.verifyEqual(F.tightest_kind, ["radar"; "radar"]);
        end

        function pairBlockedRadarKeptWhole(testCase)
            % exempt_infeasible_movers_rev1 keeps both records of the
            % blocked pair in place.
            [R, E] = test_mover_feasibility_rev1.pair_laydown(30);
            [R2, ex] = exempt_infeasible_movers_rev1([], R, E);
            testCase.verifyEqual(sort(ex.radar_id), [71; 72]);
            testCase.verifyFalse(any(R2.moving));
        end
    end

    methods (Static)
        function [R, E] = pair_laydown(offset_mhz)
            c = (2800:2840)';
            R = table([71; 72; 9], [true; true; false], [2700; 2730; 2860], {c; c; 2860}, [7; 7; 9], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            E = table([71; 72; 71], [9; 9; 72], [40; 40; offset_mhz], VariableNames=["tx", "rx", "required_mhz"]);
        end
    end
end
