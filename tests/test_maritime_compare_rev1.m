classdef test_maritime_compare_rev1 < matlab.unittest.TestCase
    %TEST_MARITIME_COMPARE_REV1 Compare each record's forbidden channels
    %   (maritime limits) with its current and planned frequency:
    %   maritime_compare_rev1 and the stage wrapper
    %   retune_maritime_compare_rev1. Made-up records only. Band 2800-3100
    %   MHz, 1 MHz channels. Expected values are worked by hand in the
    %   comments.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Static)
        function [R, L] = laydown()
            % A 2950, hole 3030-3070: allowed today; cutoff 3029; allowed
            %   channels 2800-3029 (230) and 3071-3100 (30) = 260; highest 3100.
            % B 3000, ceiling 2990-3100: must move to 2989 (-11); cutoff 2989;
            %   allowed 2800-2989 = 190.
            % C 2750, whole band 2800-3100: no channel; cutoff NaN; 0 allowed.
            % D 3040, no rows: no limit; cutoff 3100; 301 allowed.
            % E 2900, 2800-2850 and 2950-3100: allowed today; cutoff NaN
            %   (lowest forbidden channel is the band floor); allowed
            %   2851-2949 = 99; lowest 2851, highest 2949.
            % F 3050, hole 3040-3060: must move; 3039 and 3061 tie at 11 MHz,
            %   the lower wins: 3039, move -11; cutoff 3039; 301 - 21 = 280.
            ids = ["A"; "B"; "C"; "D"; "E"; "F"];
            R = table(ids, [2950; 3000; 2750; 3040; 2900; 3050], [3040; 2980; 2900; 3040; 2860; 3039], ...
                VariableNames=["record_id", "current_freq_mhz", "planned_freq_mhz"]);
            L = table(["A"; "B"; "C"; "E"; "E"; "F"; "B"], [3030; 2990; 2800; 2800; 2950; 3040; 3050], ...
                [3070; 3100; 3100; 2850; 3100; 3060; 3100], ["m6"; "m6"; "m6"; "m6"; "m6"; "m6"; "p30"], ...
                VariableNames=["record_id", "forbid_lo_mhz", "forbid_hi_mhz", "case_id"]);
        end
    end

    methods (Test)
        function statusAndCutoff(testCase)
            [R, L] = test_maritime_compare_rev1.laydown();
            C = maritime_compare_rev1([], R, L, band_mhz=[2800 3100]);
            m = C(C.case_id == "m6", :);
            testCase.verifyEqual(height(C), 12);     % 6 records x 2 cases
            testCase.verifyEqual(m.record_id', ["A" "B" "C" "D" "E" "F"]);
            testCase.verifyEqual(m.status', ["allowed today" "must move" "no channel" "no limit" "allowed today" "must move"]);
            testCase.verifyEqual(m.cutoff_mhz', [3029 2989 NaN 3100 NaN 3039]);
            testCase.verifyEqual(m.n_allowed', [260 190 0 301 99 280]);
            testCase.verifyEqual(m.nearest_allowed_mhz', [2950 2989 NaN 3040 2900 3039]);
            testCase.verifyEqual(m.move_mhz', [0 -11 NaN 0 0 -11]);
            testCase.verifyEqual(m.current_forbidden', [false true false false false true]);
            testCase.verifyEqual(m.highest_allowed_mhz', [3100 2989 NaN 3100 2949 3100]);
            testCase.verifyEqual(m.lowest_allowed_mhz', [2800 2800 NaN 2800 2851 2800]);
            testCase.verifyEqual(m.forbidden_ranges(5), "2800-2850;2950-3100");
        end

        function plannedFrequency(testCase)
            % Planned: A 3040 is in 3030-3070 (forbidden); B 2980 below 2990
            % (allowed); C 2900 is in 2800-3100 (forbidden); D has no limit;
            % E 2860 between the ranges (allowed); F 3039 below the hole
            % (allowed). (The first draft missed C.)
            [R, L] = test_maritime_compare_rev1.laydown();
            C = maritime_compare_rev1([], R, L, band_mhz=[2800 3100]);
            m = C(C.case_id == "m6", :);
            testCase.verifyEqual(m.planned_forbidden', [true false true false false false]);
        end

        function secondCase(testCase)
            % p30: only B, 3050-3100; B at 3000 is allowed, cutoff 3049; the
            % others have no limit in p30 (cutoff 3100).
            [R, L] = test_maritime_compare_rev1.laydown();
            C = maritime_compare_rev1([], R, L, band_mhz=[2800 3100]);
            p = C(C.case_id == "p30", :);
            testCase.verifyEqual(p.status', ["no limit" "allowed today" "no limit" "no limit" "no limit" "no limit"]);
            testCase.verifyEqual(p.cutoff_mhz', [3100 3049 3100 3100 3100 3100]);
        end

        function namedCaseWithNoRows(testCase)
            % A case listed in case_ids with no limit rows: every record "no limit".
            [R, L] = test_maritime_compare_rev1.laydown();
            C = maritime_compare_rev1([], R, L, band_mhz=[2800 3100], case_ids=["m6" "p30" "p10"]);
            testCase.verifyEqual(unique(C.status(C.case_id == "p10"))', "no limit");
            testCase.verifyEqual(height(C), 18);
        end

        function noCaseColumn(testCase)
            % Without case_id the limits are one case, named "".
            [R, L] = test_maritime_compare_rev1.laydown();
            L = L(L.case_id == "m6", 1:3);
            C = maritime_compare_rev1([], R(:, 1:2), L, band_mhz=[2800 3100]);
            testCase.verifyEqual(unique(C.case_id), "");
            testCase.verifyFalse(ismember("planned_forbidden", string(C.Properties.VariableNames)));
        end

        function errors(testCase)
            [R, L] = test_maritime_compare_rev1.laydown();
            L2 = L; L2.record_id(1) = "Z";                 % a limit for a record that isn't there
            testCase.verifyError(@() maritime_compare_rev1([], R, L2, band_mhz=[2800 3100]), "retune:limits");
            R2 = [R; R(1, :)];                              % repeated record
            testCase.verifyError(@() maritime_compare_rev1([], R2, L, band_mhz=[2800 3100]), "retune:limits");
            L3 = L; L3.forbid_lo_mhz(1) = 3080;             % lo above hi
            testCase.verifyError(@() maritime_compare_rev1([], R, L3, band_mhz=[2800 3100]), "retune:limits");
        end

        function stageFromCleanGmf(testCase)
            % The stage reads the step 1 clean records (NEXRAD family only,
            % record id = gmf_serial, current = gmf_freq_mhz) and a limits CSV.
            % The ATC record X is left out. Same expected values as laydown.
            d = string(tempname); mkdir(d); c = onCleanup(@() rmdir(d, "s"));
            [R, L] = test_maritime_compare_rev1.laydown();
            G = table([R.record_id; "X"], [R.current_freq_mhz; 2720], [repmat("NEXRAD", 6, 1); "ATC"], ...
                VariableNames=["gmf_serial", "gmf_freq_mhz", "family"]);
            writetable(G, fullfile(d, "clean.csv"));
            writetable(L(L.case_id == "m6", 1:3), fullfile(d, "limits.csv"));
            out = fullfile(d, "cmp.csv");
            C = retune_maritime_compare_rev1([], fullfile(d, "clean.csv"), fullfile(d, "limits.csv"), out, band_mhz=[2800 3100]);
            testCase.verifyTrue(isfile(out));
            testCase.verifyTrue(isfile(replace(out, ".csv", "_summary.csv")));
            testCase.verifyEqual(height(C), 6);
            testCase.verifyEqual(nnz(C.status == "must move"), 2);
            % A limit on a record that isn't a NEXRAD stops the stage.
            writetable(table("X", 2700, 2750, VariableNames=["record_id", "forbid_lo_mhz", "forbid_hi_mhz"]), fullfile(d, "bad.csv"));
            testCase.verifyError(@() retune_maritime_compare_rev1([], fullfile(d, "clean.csv"), fullfile(d, "bad.csv"), out, ...
                band_mhz=[2800 3100]), "retune:limits");
        end
    end
end
