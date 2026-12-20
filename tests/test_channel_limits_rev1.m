classdef test_channel_limits_rev1 < matlab.unittest.TestCase
    %TEST_CHANNEL_LIMITS_REV1 Per-record forbidden channels in step 3:
    %   read_channel_limits_rev1, apply_channel_limits_rev1,
    %   check_plan_limits_rev1, and the forbid_mhz column of
    %   cpsat_assign_rev1. Made-up records only. The CP-SAT tests are
    %   filtered when the Python that pyenv names has no ortools package.

    properties
        has_ortools (1, 1) logical = false
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            pe = pyenv;
            if strlength(pe.Executable) > 0
                st = system(sprintf('"%s" -c "import ortools" 2>/dev/null', pe.Executable));
                testCase.has_ortools = st == 0;
            end
        end
    end

    methods (Static)
        function R = recs(ids, step, cur, lo, hi)
            n = numel(ids);
            R = table(string(ids(:)), string(ids(:)), step(:), cur(:), lo(:), hi(:), zeros(n, 1), ...
                VariableNames=["record_id", "group", "step", "current_freq_mhz", "cand_lo_mhz", "cand_hi_mhz", "must_move"]);
        end
        function L = lims(ids, lo, hi)
            L = table(string(ids(:)), lo(:), hi(:), VariableNames=["record_id", "forbid_lo_mhz", "forbid_hi_mhz"]);
        end
    end

    methods (Test)
        function readValidates(testCase)
            % A range with lo above hi, or a repeated id-and-range row, stops.
            f = string(tempname) + ".csv";
            c = onCleanup(@() delete(f));
            writetable(test_channel_limits_rev1.lims(["A" "A"], [3030 2990], [3070 2995]), f);
            L = read_channel_limits_rev1([], f);
            testCase.verifyEqual(height(L), 2);
            writetable(test_channel_limits_rev1.lims("A", 3070, 3030), f);
            testCase.verifyError(@() read_channel_limits_rev1([], f), "retune:limits");
        end

        function readKeysRepeatsByCase(testCase)
            % With a case_id column the same record and range may appear once
            % per case (2 rows kept); twice in one case still stops.
            f = string(tempname) + ".csv";
            c = onCleanup(@() delete(f));
            T = test_channel_limits_rev1.lims(["A" "A"], [3030 3030], [3070 3070]);
            T.case_id = ["m6"; "p30"];
            writetable(T, f);
            L = read_channel_limits_rev1([], f);
            testCase.verifyEqual(height(L), 2);
            T.case_id = ["m6"; "m6"];
            writetable(T, f);
            testCase.verifyError(@() read_channel_limits_rev1([], f), "retune:limits");
        end

        function applySetsForbidAndMustMove(testCase)
            % A: mover 2900-3000 at 2950 today, forbidden 2940-2960 -> its
            % current frequency is forbidden, so must_move = 1 and
            % forbid_mhz = "2940-2960". B: mover, not listed -> forbid_mhz
            % "" and must_move 0.
            R = test_channel_limits_rev1.recs(["A" "B"], [1 1], [2950 2930], [2900 2900], [3000 3000]);
            R2 = apply_channel_limits_rev1([], R, test_channel_limits_rev1.lims("A", 2940, 2960), ...
                nexrad=[true; true], mover_step=1, floor_mhz=2800);
            testCase.verifyEqual(R2.forbid_mhz, ["2940-2960"; ""]);
            testCase.verifyEqual(R2.must_move, [1; 0]);
        end

        function applyPromotesFixedRecord(testCase)
            % A NEXRAD record that doesn't move (step 0) on a forbidden
            % channel becomes a mover in step 1 with the given band and must
            % move: step 0 -> 1, cand 2900-3020, must_move 1.
            R = test_channel_limits_rev1.recs("A", 0, 2990, NaN, NaN);
            R2 = apply_channel_limits_rev1([], R, test_channel_limits_rev1.lims("A", 2980, 3000), ...
                nexrad=true, mover_step=1, floor_mhz=2800, band_mhz=[2900 3020]);
            testCase.verifyEqual([R2.step R2.cand_lo_mhz R2.cand_hi_mhz R2.must_move], [1 2900 3020 1]);
        end

        function applyFloorFallback(testCase)
            % Mover with band 2900-3000 and a hole 2890-3100 covering all
            % of it: cand_lo drops to the floor 2800 (decision DM10), so
            % 2800-2889 is left.
            R = test_channel_limits_rev1.recs("A", 1, 2750, 2900, 3000);
            R2 = apply_channel_limits_rev1([], R, test_channel_limits_rev1.lims("A", 2890, 3100), ...
                nexrad=true, mover_step=1, floor_mhz=2800);
            testCase.verifyEqual(R2.cand_lo_mhz, 2800);
            testCase.verifyTrue(R2.limit_floor_used);
        end

        function applyNoChannelLeftStops(testCase)
            % Hole 2700-3100 covers the band and the floor: stop, naming A.
            R = test_channel_limits_rev1.recs("A", 1, 2750, 2900, 3000);
            testCase.verifyError(@() apply_channel_limits_rev1([], R, test_channel_limits_rev1.lims("A", 2700, 3100), ...
                nexrad=true, mover_step=1, floor_mhz=2800), "retune:limits");
        end

        function applyUnknownRecordStops(testCase)
            % A limit for a record that isn't in the records: stop (a
            % record id typo would silently drop a limit).
            R = test_channel_limits_rev1.recs("A", 1, 2750, 2900, 3000);
            testCase.verifyError(@() apply_channel_limits_rev1([], R, test_channel_limits_rev1.lims("Z", 2950, 2960), ...
                nexrad=true, mover_step=1, floor_mhz=2800), "retune:limits");
        end

        function checkPlanFindsViolations(testCase)
            % Final frequencies: A 2950 (in its hole 2940-2960: violation),
            % B 2990 (its hole is 3030-3070: fine).
            P = table(["A"; "B"], [2950; 2990], VariableNames=["radar_id", "final_freq_mhz"]);
            V = check_plan_limits_rev1([], P, test_channel_limits_rev1.lims(["A" "B"], [2940 3030], [2960 3070]));
            testCase.verifyEqual(V.radar_id, "A");
        end

        function solverAvoidsForbidden(testCase)
            % One mover A, band 2900-3000, best at the top (bonus at or
            % above 2990), with 2985-3000 forbidden: the plan takes 2984,
            % the highest allowed channel (bonus lost, but the solver still
            % moves it since moving is the first goal).
            testCase.assumeTrue(testCase.has_ortools, "ortools not installed");
            R = test_channel_limits_rev1.recs("A", 1, 2750, 2900, 3000);
            R.hint_freq_mhz = 3000;
            R.w2_freq = 1;
            R.forbid_mhz = "2985-3000";
            E = table(string.empty(0, 1), string.empty(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.plan.new_freq_mhz, 2984);
        end

        function solverMovesOffForbiddenCurrent(testCase)
            % A sits on 2950 today, forbidden 2940-2960, must_move 1, band
            % 2940-2965: the only allowed channels are 2961-2965, so it moves
            % there.
            testCase.assumeTrue(testCase.has_ortools, "ortools not installed");
            R = test_channel_limits_rev1.recs("A", 1, 2950, 2940, 2965);
            R.must_move = 1;
            R.forbid_mhz = "2940-2960";
            E = table(string.empty(0, 1), string.empty(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            S = cpsat_assign_rev1([], R, E, mode="any", seconds=10);
            testCase.verifyEqual(S.plan.moved, 1);
            testCase.verifyGreaterThanOrEqual(S.plan.new_freq_mhz, 2961);
        end

        function solverBadForbidFormatStops(testCase)
            % forbid_mhz must be lo-hi ranges separated by ";".
            R = test_channel_limits_rev1.recs("A", 1, 2950, 2940, 2965);
            R.forbid_mhz = "abc";
            E = table(string.empty(0, 1), string.empty(0, 1), zeros(0, 1), VariableNames=["a", "b", "required_mhz"]);
            testCase.verifyError(@() cpsat_assign_rev1([], R, E, mode="any", seconds=10), "retune:cpsat");
        end
    end
end
