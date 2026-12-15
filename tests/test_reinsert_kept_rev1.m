classdef test_reinsert_kept_rev1 < matlab.unittest.TestCase
    %TEST_REINSERT_KEPT_REV1 After a plan solves, each kept radar gets one
    %   more try at a new channel with every other radar on its planned
    %   frequency (red team RT-01, December 15, 2026; Nick: add that pass).
    %   Made-up radars, all on 150 MHz today, moving into 200-210 MHz in
    %   step 1. A is planned at 200 MHz.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function [radars, step, new_f, cand0] = laydown(ids, group, moving)
            % moving: true for A (planned), false for kept radars.
            n = numel(ids);
            band = (200:210)';
            cand0 = repmat({band}, n, 1);
            radars = table(string(ids(:)), logical(moving(:)), 150 * ones(n, 1), repmat({150}, n, 1), group(:), ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            new_f = 150 * ones(n, 1);
            new_f(1) = 200;                      % A's planned channel
            radars.candidates_mhz(1) = {200};
            step = double(moving(:));            % 1 for A, 0 for the kept radars
        end
    end

    methods (Test)
        function onlyOneOfTwoFits(testCase)
            % A at 200; B and C kept; every pair needs 6 MHz. B fits at
            % 206-210 (clears A's 200 by 6). Then C needs 6 from 200 and
            % from B's channel (>= 206) inside 200-210: none. Greedy in
            % kept order: B moves back in, C stays at 150.
            [radars, step, new_f, cand0] = test_reinsert_kept_rev1.laydown(["A" "B" "C"], [1 2 3], [true false false]);
            E = table(["A"; "A"; "B"], ["B"; "C"; "C"], [6; 6; 6], VariableNames=["tx", "rx", "required_mhz"]);
            kept = table(["B"; "C"], [1; 1], [3; 3], VariableNames=["radar_id", "step", "round"]);
            [radars, step, new_f, R] = reinsert_kept_rev1([], radars, E, step, new_f, cand0, kept);
            testCase.verifyEqual(R.radar_id, "B");
            testCase.verifyEqual(step, [1; 1; 0]);
            testCase.verifyEqual(radars.moving, [true; true; false]);
            testCase.verifyGreaterThanOrEqual(new_f(2), 206);
            testCase.verifyLessThanOrEqual(new_f(2), 210);
            testCase.verifyEqual(new_f(3), 150);                         % C stays where it is
            testCase.verifyEqual(R.new_freq_mhz, new_f(2));
        end

        function twoRecordRadarMovesTogether(testCase)
            % D1 and D2 are one radar (group 2): both need 3 MHz from A (200)
            % and 5 MHz from each other. Both records come back in, inside
            % 203-210 and at least 5 MHz apart.
            [radars, step, new_f, cand0] = test_reinsert_kept_rev1.laydown(["A" "D1" "D2"], [1 2 2], [true false false]);
            E = table(["A"; "A"; "D1"], ["D1"; "D2"; "D2"], [3; 3; 5], VariableNames=["tx", "rx", "required_mhz"]);
            kept = table(["D1"; "D2"], [1; 1], [2; 2], VariableNames=["radar_id", "step", "round"]);
            [~, step, new_f, R] = reinsert_kept_rev1([], radars, E, step, new_f, cand0, kept);
            testCase.verifyEqual(sort(R.radar_id), ["D1"; "D2"]);
            testCase.verifyEqual(step, [1; 1; 1]);
            testCase.verifyGreaterThanOrEqual(min(new_f(2:3)), 203);
            testCase.verifyGreaterThanOrEqual(abs(new_f(2) - new_f(3)), 5);
        end

        function nothingFitsNothingChanges(testCase)
            % B needs 20 MHz from A (200): nothing in 200-210 clears it.
            [radars, step, new_f, cand0] = test_reinsert_kept_rev1.laydown(["A" "B"], [1 2], [true false]);
            E = table("A", "B", 20, VariableNames=["tx", "rx", "required_mhz"]);
            kept = table("B", 1, 4, VariableNames=["radar_id", "step", "round"]);
            [radars2, step2, new_f2, R] = reinsert_kept_rev1([], radars, E, step, new_f, cand0, kept);
            testCase.verifyEqual(height(R), 0);
            testCase.verifyEqual(step2, step);
            testCase.verifyEqual(new_f2, new_f);
            testCase.verifyEqual(radars2.moving, radars.moving);
        end

        function exactlyRequiredIsClear(testCase)
            % B needs exactly 10 MHz from A (200): 210 is the only channel,
            % and a separation equal to the requirement clears it.
            [radars, step, new_f, cand0] = test_reinsert_kept_rev1.laydown(["A" "B"], [1 2], [true false]);
            E = table("A", "B", 10, VariableNames=["tx", "rx", "required_mhz"]);
            kept = table("B", 1, 4, VariableNames=["radar_id", "step", "round"]);
            [~, ~, new_f, R] = reinsert_kept_rev1([], radars, E, step, new_f, cand0, kept);
            testCase.verifyEqual(R.radar_id, "B");
            testCase.verifyEqual(new_f(2), 210);
        end
    end
end
