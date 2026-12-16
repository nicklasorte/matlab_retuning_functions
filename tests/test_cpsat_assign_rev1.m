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

        function badInputsFail(testCase)
            % Missing columns and unknown records raise retune:cpsat
            % (checked before Python runs, so no ortools needed).
            R = test_cpsat_assign_rev1.recs(["A" "B"], ["1" "2"], [1 1], [2860 2750], [2900 2870], [2900 2870]);
            E = table("A", "Z", 20, VariableNames=["a", "b", "required_mhz"]);
            testCase.verifyError(@() cpsat_assign_rev1([], R, E), "retune:cpsat");
            testCase.verifyError(@() cpsat_assign_rev1([], removevars(R, "step"), E), "retune:cpsat");
        end
    end
end
