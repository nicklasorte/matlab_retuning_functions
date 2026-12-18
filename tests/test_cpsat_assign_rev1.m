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
        function d = script_dir()
            d = string(fullfile(fileparts(fileparts(mfilename("fullpath"))), "python"));
        end

        function C = bad_cases()
            % field, record or row, value, mode, key in the message
            C = {"current_freq_mhz", 2, NaN, "any", "current_freq_mhz"
                 "step", 1, 1.5, "any", "step must be"
                 "cand_lo_mhz", 1, 2800.5, "any", "cand_lo_mhz"
                 "cand_lo_mhz", 1, 2820, "any", "cand_lo_mhz"
                 "record_id", 2, "A", "any", "unique"
                 "w_keep", 1, 1, "any", "optional record"
                 "group", 2, "a", "phased", "same step"
                 "required_mhz", 1, NaN, "any", "required_mhz"
                 "required_mhz", 1, -5, "any", "required_mhz"
                 "required_mhz", 1, Inf, "any", "required_mhz"};
        end

        function [R, E, mode, key] = bad_case(k)
            % Two records A (2750, 2800-2810) and B (2760, 2850-2860), row
            % 10 MHz, with one value made bad.
            C = test_cpsat_assign_rev1.bad_cases();
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["a" "b"], [1 1], [2750 2760], [2800 2850], [2810 2860]);
            E = table("A", "B", 10, VariableNames=["a", "b", "required_mhz"]);
            [fld, i, v, mode, key] = C{k, :};
            if fld == "required_mhz"
                E.required_mhz(i) = v;
            elseif fld == "w_keep"
                R.w_keep = [0; 0]; R.w_keep(i) = v; R.step(i) = 0;     % optional but can't move
            elseif fld == "group"
                R.group(i) = v; R.step(i) = 2;                         % two steps in group a
            else
                R.(fld)(i) = v;
            end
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

        function seedAndOneWorkerRepeat(testCase)
            % Nick, December 17, 2026, 22:19: the baseline is "seeded with
            % a single" worker. Six free radars with no rows and no
            % preferences: every plan that moves A (must) is optimal, so
            % only the seed and one worker fix which one. By hand: the
            % same seed and one worker give the same plan twice, and the
            % status reports workers 1 and seed 7.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            ids = ["A" "B" "C" "D" "E" "F"];
            R = test_cpsat_assign_rev1.recs(ids, string(1:6), ones(1, 6), 2750 * ones(1, 6), ...
                2800 * ones(1, 6), 2900 * ones(1, 6));
            R.w_move = [1e6; 0; 0; 0; 0; 0];
            E = table(strings(0, 1), strings(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            S1 = cpsat_assign_rev1([], R, E, mode="any", seconds=10, workers=1, seed=7);
            S2 = cpsat_assign_rev1([], R, E, mode="any", seconds=10, workers=1, seed=7);
            testCase.verifyEqual(S1.plan.new_freq_mhz, S2.plan.new_freq_mhz);
            testCase.verifyEqual(S1.plan.moved, S2.plan.moved);
            testCase.verifyEqual(S1.workers, 1);
            testCase.verifyEqual(S1.seed, 7);
            % Without a seed the status says so (-1).
            S3 = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S3.seed, -1);
            testCase.verifyEqual(S3.workers, 2);
        end

        function workLimitIsPassedAndReported(testCase)
            % Nick, December 18, 2026 ("3"): a work-based (deterministic)
            % limit for the seeded baseline. The same six free radars as
            % seedAndOneWorkerRepeat with an extra level on A. By hand: the
            % status reports dtime 0.5, wall_capped false (the wall cap is
            % 60 s), and each level a work value above 0 and at most about
            % 0.5, stopped_by optimal or work_limit; the plan repeats.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            ids = ["A" "B" "C" "D" "E" "F"];
            R = test_cpsat_assign_rev1.recs(ids, string(1:6), ones(1, 6), 2750 * ones(1, 6), ...
                2800 * ones(1, 6), 2900 * ones(1, 6));
            R.w_move = [1e6; 0; 0; 0; 0; 0];
            R.L3_below_mhz = repmat("2850", 6, 1); R.L3_w_below = repmat("1", 6, 1);
            E = table(strings(0, 1), strings(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            S1 = cpsat_assign_rev1([], R, E, mode="ordered", seconds=60, workers=1, seed=7, dtime=0.5);
            S2 = cpsat_assign_rev1([], R, E, mode="ordered", seconds=60, workers=1, seed=7, dtime=0.5);
            testCase.verifyEqual(S1.plan.new_freq_mhz, S2.plan.new_freq_mhz);
            testCase.verifyEqual(S1.dtime, 0.5);
            testCase.verifyFalse(S1.wall_capped);
            testCase.verifyNotEmpty(S1.levels);
            for q = 1:numel(S1.levels)
                testCase.verifyGreaterThan(S1.levels(q).work, 0);
                testCase.verifyLessThanOrEqual(S1.levels(q).work, 0.55);
                testCase.verifyTrue(ismember(S1.levels(q).stopped_by, ["optimal" "work_limit"]));
                % each level's wall time comes through too (red team RT-03)
                testCase.verifyGreaterThan(S1.levels(q).seconds, 0);
            end
            % Off by default: dtime 0.
            S3 = cpsat_assign_rev1([], R, E, mode="ordered", seconds=10);
            testCase.verifyEqual(S3.dtime, 0);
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

        function cycleCutWithReleasedRecordConverges(testCase)
            % Red team RT-01 (2026-12-16). A (g1, today 10, only 20) and B
            % (g2, today 20, only 10) each block the other: moving both is a
            % cycle, and moving one alone fails (A at 20 is 0 from B's 20;
            % B at 10 is 0 from A's 10). Ap (g1, optional, today 12, only
            % 30) earns 1 while kept. Best by hand: nothing moves, Ap kept,
            % objective 1. Before the fix the cut repeated the same plan
            % and the run ended CYCLE_LEFT.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "Ap" "B"], ["g1" "g1" "g2"], [1 1 1], [10 12 20], [20 30 10], [20 30 10]);
            R.w_move = [10; 0; 10];
            R.w_keep = [0; 1; 0];
            E = table(["A"; "Ap"], ["B"; "B"], [5; 5], VariableNames=["a", "b", "required_mhz"]);
            for md = ["sequenced", "phased"]
                S = cpsat_assign_rev1([], R, E, mode=md, seconds=10, max_rounds=20);
                testCase.verifyEqual(S.status, "OPTIMAL", md);
                testCase.verifyEqual(S.objective, 1, md);
                testCase.verifyEqual(S.plan.moved(:)', [0 0 0], md);
            end
        end

        function secondGoalIgnoresReleasedRecords(testCase)
            % Red team RT-02. B (today 50, 0-10, w_move 1000) can move only
            % if A (group a, today 5, optional) is released, so A is
            % released (objective 1000 + A's w_move 1 = 1001). A2 (group a,
            % today 100, 200-210, w_move 0) earns w2_stay 5 by staying. A's
            % w2_freq must not count once A is released. By hand: A2
            % stays, objective2 = 5. Before the fix the released A's
            % w2_freq (up to 10) made A2 move.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["B" "A" "A2"], ["b" "a" "a"], [1 1 1], [50 5 100], [0 0 200], [10 10 210]);
            R.w_move = [1000; 1; 0];
            R.w_keep = [0; 1; 0];
            R.w2_freq = [0; 1; 0];
            R.w2_stay = [0; 0; 5];
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.objective, 1001);
            testCase.verifyEqual(S.plan.released(:)', [0 1 0]);
            testCase.verifyEqual(S.plan.moved(3), 0);
            testCase.verifyEqual(S.objective2, 5);
        end

        function statusReportsBothGoals(testCase)
            % Red team RT-03. With a second goal, the first goal's status is
            % reported too, and status is the weaker of the two. Small
            % problem: both OPTIMAL.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["X" "Y"], ["x" "y"], [1 1], [2750 2760], [2800 2800], [2900 2900]);
            R.w2_freq = [1; 1];
            E = table("X", "Y", 30, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.status_first, "OPTIMAL");
            testCase.verifyEqual(S.status, "OPTIMAL");
        end

        function fixedRecordBindsItsGroupsMover(testCase)
            % Red team RT-04. F (group g, never moves, at 5) and M (group g,
            % today 50, 0-10), row 20. Records of one radar meet their row
            % new to new; F stays at 5, so M needs |f - 5| >= 20, which no
            % channel in 0-10 gives. By hand: M doesn't move, objective 0.
            % Before the fix M moved to 0 (5 MHz from F).
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["F" "M"], ["g" "g"], [0 1], [5 50], [5 0], [5 10]);
            E = table("F", "M", 20, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.plan.moved(:)', [0 0]);
            testCase.verifyEqual(S.objective, 0);
        end

        function numericLookingIdsRoundTrip(testCase)
            % Red team RT-09. IDs that read as numbers keep their text.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["001" "08081e4"], ["1" "2"], [1 1], [2750 2760], [2800 2850], [2810 2860]);
            E = table("001", "08081e4", 10, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.plan.record_id(:)', ["001" "08081e4"]);
            testCase.verifyEqual(S.plan.moved(:)', [1 1]);
        end

        function badValuesFail(testCase)
            % Red team RT-05, RT-06, RT-07: inputs that used to pass
            % silently now stop with retune:cpsat.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["a" "b"], [1 1], [2750 2760], [2800 2850], [2810 2860]);
            E = table("A", "B", 10, VariableNames=["a", "b", "required_mhz"]);
            for v = [NaN, -5, Inf]                                      % RT-06
                E2 = E; E2.required_mhz = v;
                testCase.verifyError(@() cpsat_assign_rev1([], R, E2, seconds=5), "retune:cpsat", "required " + v);
            end
            R2 = R; R2.cand_lo_mhz(1) = 2800.5;                       % RT-07: off-grid range
            testCase.verifyError(@() cpsat_assign_rev1([], R2, E, seconds=5), "retune:cpsat");
            R2 = R; R2.cand_lo_mhz(1) = 2820; R2.cand_hi_mhz(1) = 2810;   % RT-07: low above high
            testCase.verifyError(@() cpsat_assign_rev1([], R2, E, seconds=5), "retune:cpsat");
            R2 = R; R2.step(1) = 1.5;                                 % RT-07: step not an integer
            testCase.verifyError(@() cpsat_assign_rev1([], R2, E, seconds=5), "retune:cpsat");
            R2 = R; R2.current_freq_mhz(2) = NaN;                     % RT-07: no current frequency
            testCase.verifyError(@() cpsat_assign_rev1([], R2, E, seconds=5), "retune:cpsat");
            R3 = test_cpsat_assign_rev1.recs(["a" "b" "c"], ["G" "G" "H"], [1 2 2], [2750 2755 2760], [2800 2820 2850], [2810 2830 2860]);
            E3 = table("a", "c", 10, VariableNames=["a", "b", "required_mhz"]);   % RT-05: two steps in group G
            testCase.verifyError(@() cpsat_assign_rev1([], R3, E3, mode="phased", seconds=5), "retune:cpsat");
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

        function releasedRecordEarnsNoStayCredit(testCase)
            % Red team RT-11 (re-review), survivor C3. B (today 50, 0-10,
            % w_move 1000) can move only if A (group a, today 5, optional)
            % is released, so A is released. A has w2_stay 7: a released
            % record isn't kept, so it earns no stay credit. By hand:
            % objective 1001, A released, objective2 0 (7 if the kept
            % condition were dropped).
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["B" "A"], ["b" "a"], [1 1], [50 5], [0 0], [10 10]);
            R.w_move = [1000; 1];
            R.w_keep = [0; 1];
            R.w2_stay = [0; 7];
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.objective, 1001);
            testCase.verifyEqual(S.plan.released(:)', [0 1]);
            testCase.verifyEqual(S.objective2, 0);
        end

        function statusIsTheWeakerSolve(testCase)
            % Red team RT-11 (re-review), survivor C4: status is the weaker
            % of the two solves, whichever is weaker. By hand: FEASIBLE
            % then OPTIMAL -> FEASIBLE; OPTIMAL then FEASIBLE -> FEASIBLE;
            % OPTIMAL then OPTIMAL -> OPTIMAL.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            pe = pyenv;
            d = test_cpsat_assign_rev1.script_dir();
            code = "import sys; sys.path.insert(0, '" + d + "'); import cpsat_assign_rev1 as m; " + ...
                "from ortools.sat.python import cp_model as c; " + ...
                "print(m.weaker_status(c.FEASIBLE, c.OPTIMAL) == c.FEASIBLE, " + ...
                "m.weaker_status(c.OPTIMAL, c.FEASIBLE) == c.FEASIBLE, " + ...
                "m.weaker_status(c.OPTIMAL, c.OPTIMAL) == c.OPTIMAL)";
            [st, out] = system(sprintf('"%s" -c "%s" 2>&1', pe.Executable, code));
            testCase.verifyEqual(st, 0, out);
            testCase.verifyEqual(strtrim(string(out)), "True True True");
        end

        function matlabChecksStopBeforePython(testCase)
            % Red team RT-11 (re-review), survivors C6 to C13: each bad
            % input stops in MATLAB, before any Python runs. The Python
            % given is /usr/bin/false, so an input that reached it would
            % fail with "CP-SAT run failed" instead of the check's message.
            for k = 1:size(test_cpsat_assign_rev1.bad_cases(), 1)
                [R, E, mode, key] = test_cpsat_assign_rev1.bad_case(k);
                try
                    cpsat_assign_rev1([], R, E, mode=mode, seconds=5, python="/usr/bin/false");
                    testCase.verifyFail("case " + k + " (" + key + ") did not stop");
                catch err
                    testCase.verifyEqual(string(err.identifier), "retune:cpsat", "case " + k);
                    testCase.verifySubstring(lower(string(err.message)), key, "case " + k);
                    testCase.verifyFalse(contains(err.message, "CP-SAT run failed"), "case " + k + " reached Python");
                end
            end
        end

        function pythonChecksStopDirectly(testCase)
            % Red team RT-11 (re-review): the same inputs written straight
            % to the solver script (no MATLAB checks) make it exit with the
            % check's message.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            pe = pyenv;
            script = fullfile(test_cpsat_assign_rev1.script_dir(), "cpsat_assign_rev1.py");
            d = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            cols = ["record_id", "group", "step", "current_freq_mhz", "cand_lo_mhz", "cand_hi_mhz", "w_move", ...
                "bonus_at_or_above_mhz", "w_bonus", "penalty_below_mhz", "w_penalty", "hint_freq_mhz", "must_move", "w_keep", ...
                "w2_stay", "w2_freq", "w2_below", "thr2_below_mhz", "w2_above", "thr2_at_or_above_mhz"];
            for k = 1:size(test_cpsat_assign_rev1.bad_cases(), 1)
                [R, E, mode, key] = test_cpsat_assign_rev1.bad_case(k);
                for v = cols(~ismember(cols, string(R.Properties.VariableNames)))
                    R.(v) = zeros(height(R), 1);
                end
                fr = fullfile(d, "r" + k + ".csv"); fe = fullfile(d, "e" + k + ".csv");
                writetable(R(:, cols), fr);
                writetable(E, fe);
                [st, out] = system(sprintf('"%s" "%s" "%s" "%s" "%s" "%s" %s 5 1 10 2>&1', pe.Executable, script, fr, fe, ...
                    fullfile(d, "o" + k + ".csv"), fullfile(d, "s" + k + ".json"), mode));
                testCase.verifyNotEqual(st, 0, "case " + k + " (" + key + ") ran");
                testCase.verifySubstring(lower(string(out)), key, "case " + k);
            end
        end

        function orderedFindsTheChainOrder(testCase)
            % Mode "ordered": the switch order is modeled directly (an
            % integer position per radar). A (today 2750) can only go to
            % 2760, B's current channel; B (today 2760) can only go to 2900.
            % Row 20 MHz. By hand: both move, B switches first (switch_seq
            % B 1, A 2), objective 2, and no cycle cuts.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["a" "b"], [1 1], [2750 2760], [2760 2900], [2760 2900]);
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="ordered", seconds=10);
            testCase.verifyEqual(S.objective, 2);
            testCase.verifyEqual(S.plan.switch_seq(:)', [2 1]);
            testCase.verifyEqual(S.cuts, 0);
            testCase.verifyEqual(S.status, "OPTIMAL");
        end

        function orderedRefusesASwap(testCase)
            % A (2750) can only go to 2760 and B (2760) only to 2750, row
            % 20. Each new channel is the other's current one: whoever
            % switches first lands on a channel still in use, and the two
            % new channels are 10 MHz apart. By hand: no radar moves
            % (objective 0), with no cycle cuts.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["a" "b"], [1 1], [2750 2760], [2760 2750], [2760 2750]);
            E = table("A", "B", 20, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="ordered", seconds=10);
            testCase.verifyEqual(S.objective, 0);
            testCase.verifyEqual(S.cuts, 0);
        end

        function orderedMatchesSequenced(testCase)
            % The direct order model and the cycle-cut loop are both exact,
            % so on random small problems (5 radars, channels 2700-2760,
            % rows 5 to 30 MHz) their optimal objectives agree.
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            rs = RandStream("mrg32k3a", Seed=7);
            n_ok = 0;
            for t = 1:25
                n = 5;
                ids = "r" + (1:n);
                cur = 2700 + randi(rs, 60, 1, n);
                lo = 2700 + randi(rs, 30, 1, n); hi = lo + randi(rs, 30, 1, n);
                R = test_cpsat_assign_rev1.recs(ids, ids, ones(1, n), cur, lo, hi);
                [a, b] = find(triu(rand(rs, n) < 0.7, 1));
                E = table(ids(a)', ids(b)', 5 + randi(rs, 25, numel(a), 1), VariableNames=["a", "b", "required_mhz"]);
                if isempty(a), continue, end
                S1 = cpsat_assign_rev1([], R, E, mode="sequenced", seconds=10);
                S2 = cpsat_assign_rev1([], R, E, mode="ordered", seconds=10);
                if S1.status ~= "OPTIMAL" || S2.status ~= "OPTIMAL", continue, end
                testCase.verifyEqual(S2.objective, S1.objective, "trial " + t);
                testCase.verifyEqual(S2.cuts, 0, "trial " + t);
                n_ok = n_ok + 1;
            end
            testCase.verifyGreaterThan(n_ok, 15);
        end

        function secondGoalMhzOver(testCase)
            % w2_over with thr2_over_mhz: weight per MHz of a moved, kept
            % record's new frequency above the threshold. N (today 2750,
            % 2970-3100) must clear K (fixed at 2990, row 25 MHz): N at
            % 2965 or below, or 3015 or above, so 3015-3100. M (today 2760,
            % 2900-2950) moves below the threshold. Both w2_over 1, thr
            % 3000. By hand: N at 3015, M anywhere, objective2 -15 (M adds
            % 0: no negative MHz over).
            testCase.assumeTrue(testCase.has_ortools, "no ortools");
            R = test_cpsat_assign_rev1.recs(["N" "M" "K"], ["n" "m" "k"], [1 1 0], [2750 2760 2990], [2970 2900 2990], [3100 2950 2990]);
            R.w2_over = [1; 1; 0];
            R.thr2_over_mhz = [3000; 3000; NaN];
            E = table("N", "K", 25, VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.objective, 2);
            testCase.verifyEqual(S.plan.new_freq_mhz(1), 3015);
            testCase.verifyEqual(S.objective2, -15);
        end
    end
end
