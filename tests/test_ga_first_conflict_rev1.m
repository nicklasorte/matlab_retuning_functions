classdef test_ga_first_conflict_rev1 < matlab.unittest.TestCase
    %TEST_GA_FIRST_CONFLICT_REV1 Fitness that walks the node groups in
    %   order and stops at the first conflict (early exit), as Nick's
    %   while_fitness_check_group_rev2 does.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Test)
        function handWorked(testCase)
            % Rows in check order (positions): 1-2 needs 10, 1-3 needs 10,
            % 2-3 needs 5. Candidate values per position: 3 nodes.
            % Plan 1: 100, 105, 120 -> row 1 |100-105| = 5 < 10: first
            %   conflict in group 1, lead 0, row 1.
            % Plan 2: 100, 110, 112 -> rows 1, 2 clear (10, 12); row 3
            %   |110-112| = 2 < 5: group 2, lead 1, row 3.
            % Plan 3: 100, 110, 120 -> no conflict: lead = n = 3, row 0.
            F = [100 105 120; 100 110 112; 100 110 120];
            fa = [1; 1; 2]; sb = [2; 3; 3]; req = [10; 10; 5];
            [lead, row] = ga_first_conflict_rev1([], F, fa, sb, req, true(3, 1), block=1);
            testCase.verifyEqual(lead, [0; 1; 3]);
            testCase.verifyEqual(row, [1; 3; 0]);
            % Inactive rows are skipped: with row 1 off, plan 1 clears row
            % 2 (|100-120| = 20) and row 3 (|105-120| = 15): lead 3.
            [lead, row] = ga_first_conflict_rev1([], F, fa, sb, req, [false; true; true]);
            testCase.verifyEqual(lead, [3; 1; 3]);
            testCase.verifyEqual(row, [0; 3; 0]);
        end

        function sameAsFullCheck(testCase)
            % Random rows sorted by group and random plans: the early-exit
            % walk gives the same first conflict as checking every row, for
            % every block size.
            rs = RandStream("mrg32k3a", Seed=4);
            n = 40; ne = 300;
            fa = sort(randi(rs, n - 1, ne, 1));
            sb = fa + randi(rs, 3, ne, 1);
            sb = min(sb, n);
            req = randi(rs, 20, ne, 1);
            F = 2800 + randi(rs, 100, 64, n);
            act = rand(rs, ne, 1) > 0.2;
            conf = abs(F(:, fa) - F(:, sb)) < req' & act';
            [has, j] = max(conf, [], 2);
            want_lead = repmat(n, 64, 1);
            want_lead(has) = fa(j(has)) - 1;
            want_row = zeros(64, 1);
            want_row(has) = j(has);
            for b = [1 7 64 1000]
                [lead, row] = ga_first_conflict_rev1([], F, fa, sb, req, act, block=b);
                testCase.verifyEqual(lead, want_lead, "block " + b);
                testCase.verifyEqual(row, want_row, "block " + b);
            end
        end
    end
end
