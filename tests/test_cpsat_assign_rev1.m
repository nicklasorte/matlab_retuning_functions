classdef test_cpsat_assign_rev1 < matlab.unittest.TestCase
    %TEST_CPSAT_ASSIGN_REV1 MATLAB calling OR-Tools CP-SAT. Made-up
    %   records. Every test is skipped (filtered) when the Python that
    %   pyenv names has no ortools package.

    properties
        has_ortools (1, 1) logical = false
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
            pe = pyenv;
            if strlength(pe.Executable) > 0
                st = system(sprintf('"%s" -c "import ortools" 2>/dev/null', pe.Executable));
                testCase.has_ortools = st == 0;
            end
        end
    end

    methods (Static)
        function R = recs(ids, grp, step, cur, lo, hi)
            R = table(string(ids(:)), string(grp(:)), step(:), cur(:), lo(:), hi(:), ...
                VariableNames=["record_id", "group", "step", "current_freq_mhz", "cand_lo_mhz", "cand_hi_mhz"]);
        end
    end

    methods (Test)
        function sequencedFreesTheBlockersChannel(testCase)
            % A today 2860 MHz, only 2900; B today 2750, only 2870; row 20.
            % Any order: B at 2870 is 10 from A's current 2860 (< 20), so
            % only A moves (objective 1). Sequenced: A first (2900), then B
            % at 2870 (30 from 2900); both move, A switches first.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["1" "2"], [1 1], [2860 2750], [2900 2870], [2900 2870]);
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.status, "OPTIMAL");
            testCase.verifyEqual(S.plan.moved(:)', [1 0]);
            testCase.verifyEqual(S.objective, 1);
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.plan.moved(:)', [1 1]);
            testCase.verifyEqual(S.plan.new_freq_mhz(:)', [2900 2870]);
            testCase.verifyEqual(S.plan.switch_seq(:)', [1 2]);
        end

        function offGridFixedRadarIsExact(testCase)
            % F never moves at 2884.5 MHz; row F-A 3 MHz; A may use
            % 2886-2888. Clear means |f - 2884.5| >= 3: 2886 (1.5) and
            % 2887 (2.5) fail, 2888 (3.5) passes. Expected A = 2888.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["F" "A"], ["f" "a"], [0 1], [2884.5 2750], [2884 2886], [2885 2888]);
            E = table("F", "A", 3, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.plan.new_freq_mhz(2), 2888);
            testCase.verifyEqual(S.plan.new_freq_mhz(1), 2884.5);
            testCase.verifyEqual(S.plan.moved(1), 0);
        end

        function radarRecordsMoveTogether(testCase)
            % C and D are one radar (group g). G never moves at 2900; row
            % D-G 60; both list 2850-2900. D can't clear 2900 by 60 inside
            % 2850-2900 (at most 50 away), so neither record moves: plan
            % moved [0 0 0], objective 0.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["C" "D" "G"], ["g" "g" "h"], [1 1 0], [2710 2740 2900], [2850 2850 2900], [2900 2900 2900]);
            E = table(["C"; "D"], ["D"; "G"], [30; 60], VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.plan.moved(:)', [0 0 0]);
            testCase.verifyEqual(S.objective, 0);
        end

        function bonusPrefersHighChannels(testCase)
            % One mover, channels 2800-3100, bonus 1000 at or above
            % 2900 MHz: objective 1 (move) + 1000 (bonus) = 1001, and the
            % plan frequency is at least 2900.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs("N", "n", 1, 2850, 2800, 3100);
            R.bonus_at_or_above_mhz = 2900;
            R.w_bonus = 1000;
            E = table(strings(0, 1), strings(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.objective, 1001);
            testCase.verifyGreaterThanOrEqual(S.plan.new_freq_mhz, 2900);
        end

        function mustMoveForcesAMove(testCase)
            % A today 2860, only 2900; B today 2750, only 2870; row 20; any
            % order. Without must_move only A moves (B blocked by A's
            % current 2860). With must_move = 1 on B, B can't move, so the
            % solve has no plan: retune:cpsat.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["1" "2"], [1 1], [2860 2750], [2900 2870], [2900 2870]);
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            R.must_move = [0; 1];
            testCase.verifyError(@() cpsat_assign_rev1([], R, E, mode="any", seconds=10), "retune:cpsat");
            % Sequenced: both can move, so must_move on B is met.
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.plan.moved(:)', [1 1]);
        end

        function secondGoalBreaksTies(testCase)
            % A must clear (w_move 1e6). C may move or stay (w_move 0) with
            % no rows: the first goal is the same either way (1e6). Second
            % goal w2_stay = 1 on C: C stays, objective2 = 1. Second goal
            % w2_freq = 1 on A (credit per MHz): A ends at its top channel
            % 2900, objective2 = 2900.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "C"], ["1" "2"], [1 1], [2750 2850], [2800 2800], [2900 2900]);
            R.w_move = [1e6; 0];
            E = table(strings(0, 1), strings(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            R.w2_stay = [0; 1];
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.objective, 1e6);
            testCase.verifyEqual(S.plan.moved(:)', [1 0]);
            testCase.verifyEqual(S.objective2, 1);
            R.w2_stay = [0; 0];
            R.w2_freq = [1; 0];
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.plan.new_freq_mhz(1), 2900);
            testCase.verifyEqual(S.objective2, 2900);
        end

        function secondGoalCountsThresholds(testCase)
            % One mover A (must clear), channels 2800-2900. w2_below = 1
            % below 2850 (penalty) and w2_above = 1 at or above 2895
            % (penalty, a band-edge count): the best second goal is 0, with
            % A in 2850-2894.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs("A", "1", 1, 2750, 2800, 2900);
            R.w_move = 1e6;
            R.w2_below = 1; R.thr2_below_mhz = 2850;
            R.w2_above = 1; R.thr2_at_or_above_mhz = 2895;
            E = table(strings(0, 1), strings(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.objective2, 0);
            testCase.verifyGreaterThanOrEqual(S.plan.new_freq_mhz, 2850);
            testCase.verifyLessThan(S.plan.new_freq_mhz, 2895);
        end

        function phasedRunsStepsInOrder(testCase)
            % Mode "phased": every step-1 radar switches before any step-2
            % radar; inside a step the solver picks the order. A today 2860
            % MHz may use only 2900; B today 2750 may use only 2870; row 20.
            % A step 1, B step 2: A switches first (2900 clears B's 2750 by
            % 150), then B (2870 clears A's new 2900 by 30): both move,
            % objective 2, A first.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["1" "2"], [1 2], [2860 2750], [2900 2870], [2900 2870]);
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="phased", seconds=10);
            testCase.verifyEqual(S.plan.moved(:)', [1 1]);
            testCase.verifyEqual(S.plan.switch_seq(:)', [1 2]);
            % Steps swapped (B step 1, A step 2): B must switch while A is
            % still at 2860; 2870 is 10 MHz from it (< 20), so B can't move.
            % A moves (2900 clears B's 2750). Objective 1. Sequenced mode,
            % free to order, moves both (A first).
            R.step = [2; 1];
            S = cpsat_assign_rev1([], R, E, mode="phased", seconds=10);
            testCase.verifyEqual(S.plan.moved(:)', [1 0]);
            testCase.verifyEqual(S.objective, 1);
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.plan.moved(:)', [1 1]);
        end

        function optionalRecordReleasedWhenItBlocks(testCase)
            % Radar A has two records: A1 today 2750 MHz (w_move 100) and A2
            % today 2850 MHz, optional (w_keep 1). Both may use 2800-2900
            % MHz; their pair offset is 120 MHz, more than the band is
            % wide, so they can't both sit in it. Releasing A2 lets A1 move:
            % 100 (A1 cleared) beats 1 (A2 kept). Expected: A1 moved, A2
            % released, objective 100.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A1" "A2"], ["a" "a"], [1 1], [2750 2850], [2800 2800], [2900 2900]);
            R.w_move = [100; 0]; R.w_keep = [0; 1];
            E = table("A1", "A2", 120, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.status, "OPTIMAL");
            testCase.verifyEqual(S.plan.moved(1), 1);
            testCase.verifyEqual(S.plan.released(:)', [0 1]);
            testCase.verifyEqual(S.objective, 100);
        end

        function optionalRecordKeptWhenItFits(testCase)
            % Same radar with a 50 MHz offset: A1 and A2 both fit (for
            % example 2800 and 2850 MHz), so A2 is kept: objective 100 + 1.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A1" "A2"], ["a" "a"], [1 1], [2750 2850], [2800 2800], [2900 2900]);
            R.w_move = [100; 0]; R.w_keep = [0; 1];
            E = table("A1", "A2", 50, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.plan.released(:)', [0 0]);
            testCase.verifyEqual(S.objective, 101);
            testCase.verifyGreaterThanOrEqual(abs(diff(S.plan.new_freq_mhz)), 50);
        end

        function releasedRecordBindsNothing(testCase)
            % C today 2770 MHz must reach 2800-2900 MHz (w_move 100). B2
            % (radar B, optional, today 2850 MHz, may move in 2800-2900)
            % needs 200 MHz from C, which no channel pair in the band gives.
            % B1 (radar B, today 2700 MHz, w_move 100) has no rows. Best:
            % release B2; C and B1 both move: objective 200. A released
            % record that was cleared counts too: B2 in 2850 isn't a core
            % record, so it adds nothing.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["C" "B1" "B2"], ["c" "b" "b"], [1 1 1], [2770 2700 2850], ...
                [2800 2800 2800], [2900 2900 2900]);
            R.w_move = [100; 100; 0]; R.w_keep = [0; 0; 1];
            E = table("C", "B2", 200, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.plan.moved(1:2)', [1 1]);
            testCase.verifyEqual(S.plan.released(:)', [0 0 1]);
            testCase.verifyEqual(S.objective, 200);
        end

        function releasingClearsACoreRecord(testCase)
            % D2 today 2760 MHz is optional with w_move 100 and w_keep 1;
            % its radar's other record D1 sits at 2850 MHz (mover). A fixed
            % record F at 2850.5 MHz needs 200 MHz from D2, so D2 can't
            % move anywhere in 2800-2900. Releasing D2 clears it from
            % 2700-2800 MHz and earns its w_move: objective 100. Keeping
            % it (unmoved) earns only 1.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["D1" "D2" "F"], ["d" "d" "f"], [1 1 0], [2850 2760 2850.5], ...
                [2800 2800 2850], [2900 2900 2851]);
            R.w_move = [0; 100; 0]; R.w_keep = [0; 1; 0];
            E = table("D2", "F", 200, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
            testCase.verifyEqual(S.plan.released(2), 1);
            testCase.verifyEqual(S.objective, 100);
        end

        function badInputsFail(testCase)
            % Missing columns and unknown records raise retune:cpsat
            % (checked before Python runs, so no ortools needed).
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["1" "2"], [1 1], [2860 2750], [2900 2870], [2900 2870]);
            E = table("A", "Z", 20, VariableNames=["a", "b", "required_mhz"]);
            testCase.verifyError(@() cpsat_assign_rev1([], R, E), "retune:cpsat");
            testCase.verifyError(@() cpsat_assign_rev1([], removevars(R, "step"), E), "retune:cpsat");
            R.w_keep = [1; 0]; R.step = [0; 1];    % an optional record must be able to move
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            testCase.verifyError(@() cpsat_assign_rev1([], R, E), "retune:cpsat");
        end
    end
end
