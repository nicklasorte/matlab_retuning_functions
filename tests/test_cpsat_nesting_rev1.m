classdef test_cpsat_nesting_rev1 < matlab.unittest.TestCase
    %TEST_CPSAT_NESTING_REV1 When one CP-SAT problem's plans all fit a looser one.
    %   Made-up records. By hand: X is nested in Y when the records and
    %   goal columns match, X's candidate ranges sit inside Y's, and every
    %   row of Y is in X at least as large.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Test)
        function sameProblemIsNested(testCase)
            [R, E] = base();
            [ok, why] = cpsat_nesting_rev1(R, E, R, E);
            testCase.verifyTrue(ok, why);
        end

        function narrowerRangesAndLargerRowsAreNested(testCase)
            % X: a's range 2810-2890 inside Y's 2800-2900; row a-b 30 >= 20;
            % an extra row a-c 5 (Y has none, so 0): nested.
            [Ry, Ey] = base();
            Rx = Ry; Rx.cand_lo_mhz(1) = 2810; Rx.cand_hi_mhz(1) = 2890;
            Ex = Ey; Ex.required_mhz(1) = 30;
            Ex = [Ex; table("a", "c", 5, VariableNames=Ex.Properties.VariableNames)];
            [ok, why] = cpsat_nesting_rev1(Rx, Ex, Ry, Ey);
            testCase.verifyTrue(ok, why);
            testCase.verifyFalse(cpsat_nesting_rev1(Ry, Ey, Rx, Ex));    % the other way round
        end

        function widerRangeIsNotNested(testCase)
            % X's a reaches 2910, outside Y's 2900: not nested.
            [Ry, Ey] = base();
            Rx = Ry; Rx.cand_hi_mhz(1) = 2910;
            [ok, why] = cpsat_nesting_rev1(Rx, Ey, Ry, Ey);
            testCase.verifyFalse(ok);
            testCase.verifyTrue(contains(why, "range"));
        end

        function missingOrSmallerRowIsNotNested(testCase)
            % X drops Y's row a-b (0 < 20), or has it at 10 < 20: not nested.
            [Ry, Ey] = base();
            testCase.verifyFalse(cpsat_nesting_rev1(Ry, Ey(2:end, :), Ry, Ey));
            Ex = Ey; Ex.required_mhz(1) = 10;
            [ok, why] = cpsat_nesting_rev1(Ry, Ex, Ry, Ey);
            testCase.verifyFalse(ok);
            testCase.verifyTrue(contains(why, "row"));
        end

        function goalColumnsMustMatch(testCase)
            % A different weight, a different step, or another record: not nested.
            [Ry, Ey] = base();
            Rx = Ry; Rx.w_move(2) = 5;
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            Rx = Ry; Rx.step(2) = 2;
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            Rx = Ry; Rx.record_id(3) = "d";
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            Rx = Ry; Rx.L3_below_mhz(1) = "2800";    % lower threshold: less penalty in X
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
        end

        function largerPenaltiesAreNested(testCase)
            % Goal levels only subtract penalties (weights 0 and up): a
            % record below a threshold, MHz short of one, MHz over one. By
            % hand: X's goal can't beat Y's on any plan when X's below
            % threshold is higher (2820 >= 2810), its weight larger (6 >= 5),
            % its over threshold lower (2990 <= 3000): nested. Each of the
            % opposite changes alone: not nested.
            [Ry, Ey] = base();
            Rx = Ry; Rx.L3_below_mhz(1) = "2820"; Rx.L3_w_below(1) = "6"; Rx.L4_over_mhz(1) = "2990";
            [ok, why] = cpsat_nesting_rev1(Rx, Ey, Ry, Ey);
            testCase.verifyTrue(ok, why);
            Rx = Ry; Rx.L3_w_below(1) = "4";
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            Rx = Ry; Rx.L4_over_mhz(1) = "3010";
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
        end

        function addedPenaltyIsNestedDroppedIsNot(testCase)
            % X adds a penalty on b (Y has none): nested. X drops a's
            % penalty: not nested. A term with weight 0 counts for nothing;
            % a threshold with no weight at all is an input the solver
            % rejects (lengths differ), so it isn't nested.
            [Ry, Ey] = base();
            Rx = Ry; Rx.L3_below_mhz(2) = "2850"; Rx.L3_w_below(2) = "2";
            testCase.verifyTrue(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            Rx = Ry; Rx.L3_below_mhz(1) = ""; Rx.L3_w_below(1) = "";
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            Rx = Ry; Rx.L4_over_mhz(2) = "2950"; Rx.L4_w_over(2) = "0";    % weight 0: no term
            testCase.verifyTrue(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            Rx = Ry; Rx.L4_over_mhz(2) = "2950";    % a threshold with no weight: the solver stops on it
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
        end

        function negativeWeightsMustMatch(testCase)
            % A negative weight is a reward: no direction is safe, so any
            % change (even a larger reward threshold) is not nested.
            [Ry, Ey] = base();
            Ry.L3_w_below(1) = "-1";
            Rx = Ry; Rx.L3_below_mhz(1) = "2820";
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
            testCase.verifyTrue(cpsat_nesting_rev1(Ry, Ey, Ry, Ey));
        end

        function boundsFromADominatedProblemKeepTheAnswer(testCase)
            % Solver check. Y: movers a, b in 2800-2900 (today 2750, 2760),
            % row a-b 20 MHz, level 3 penalizes each below 2850 (weight 1).
            % X: row 40 MHz, threshold 2870, weight 2 (nested by
            % largerPenaltiesAreNested). X solved with Y's bounds gives the
            % same goal values as X solved alone. By hand: both move (goal 1
            % equal); X's level 3 best is 0 (2870 and 2900 are 30 apart, so
            % one sits below 2870: -2); with 40 MHz both can't be at or
            % above 2870, so X's level 3 is -2; Y's is 0 (2850, 2870).
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            Ry = table(["a"; "b"], ["A"; "B"], [1; 1], [2750; 2760], [2800; 2800], [2900; 2900], ...
                ["2850"; "2850"], ["1"; "1"], VariableNames=["record_id", "group", "step", "current_freq_mhz", ...
                "cand_lo_mhz", "cand_hi_mhz", "L3_below_mhz", "L3_w_below"]);
            Ey = table("a", "b", 20, VariableNames=["a", "b", "required_mhz"]);
            Rx = Ry; Rx.L3_below_mhz(:) = "2870"; Rx.L3_w_below(:) = "2";
            Ex = Ey; Ex.required_mhz = 40;
            testCase.verifyTrue(cpsat_nesting_rev1(Rx, Ex, Ry, Ey));
            Sy = cpsat_assign_rev1([], Ry, Ey, mode="any", seconds=10);
            B = table([1; 3], [Sy.bound; Sy.levels(1).bound], [Sy.objective; Sy.levels(1).objective], ...
                VariableNames=["goal", "upper", "ref"]);
            Sx = cpsat_assign_rev1([], Rx, Ex, mode="any", seconds=10);
            Sb = cpsat_assign_rev1([], Rx, Ex, mode="any", seconds=10, bounds=B);
            testCase.verifyEqual(Sy.levels(1).objective, 0);
            testCase.verifyEqual(Sx.levels(1).objective, -2);
            testCase.verifyEqual([Sb.objective, Sb.levels(1).objective], [Sx.objective, Sx.levels(1).objective]);
            testCase.verifyEqual(Sb.bounds_applied(:)', [1, 3]);
        end

        function hintsAndRowOrderDontMatter(testCase)
            % Hints differ and rows come in another order (and a-b given as
            % b-a): still nested. Rows are directed, so b-a is a different
            % row: Y's a-b must appear as a-b in X.
            [Ry, Ey] = base();
            Rx = Ry; Rx.hint_freq_mhz(:) = 2850;
            Ex = Ey(end:-1:1, :);
            testCase.verifyTrue(cpsat_nesting_rev1(Rx, Ex, Ry, Ey));
            Ex = Ey; Ex.a(1) = "b"; Ex.b(1) = "a";
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ex, Ry, Ey));
        end
    end
end

function [R, E] = base()
R = table(["a"; "b"; "c"], ["A"; "B"; "C"], [1; 1; 0], [2750; 2760; 2850], [2800; 2800; NaN], [2900; 2900; NaN], ...
    [1000; 0; 0], NaN(3, 1), ["2810"; ""; ""], ["5"; ""; ""], ["3000"; ""; ""], ["1"; ""; ""], ...
    VariableNames=["record_id", "group", "step", "current_freq_mhz", "cand_lo_mhz", "cand_hi_mhz", "w_move", ...
    "hint_freq_mhz", "L3_below_mhz", "L3_w_below", "L4_over_mhz", "L4_w_over"]);
E = table(["a"; "b"], ["b"; "c"], [20; 40], VariableNames=["a", "b", "required_mhz"]);
end
