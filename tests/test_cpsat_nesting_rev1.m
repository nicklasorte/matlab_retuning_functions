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
            Rx = Ry; Rx.L3_below_mhz(1) = "2820";
            testCase.verifyFalse(cpsat_nesting_rev1(Rx, Ey, Ry, Ey));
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
    [1000; 0; 0], NaN(3, 1), ["2810"; ""; ""], VariableNames=["record_id", "group", "step", "current_freq_mhz", ...
    "cand_lo_mhz", "cand_hi_mhz", "w_move", "hint_freq_mhz", "L3_below_mhz"]);
E = table(["a"; "b"], ["b"; "c"], [20; 40], VariableNames=["a", "b", "required_mhz"]);
end
