classdef test_step3_keeps_ga_conflicts_rev1 < matlab.unittest.TestCase
    %TEST_STEP3_KEEPS_GA_CONFLICTS_REV1 Step 3 finishes when the exact
    %   search hits its limit and the GA can't clear every conflict: the
    %   movers at the conflicting ends stay in place and the search runs
    %   again (Nick, December 15, 2026). Made-up radars and bands:
    %     S1, S2, S3  family A, 150 MHz today, move into 200-210 MHz (11
    %                 channels), each pair needs 6 MHz: three radars need
    %                 12 MHz, so no plan moves all three (planted infeasible).
    %     S4          family B at 500 MHz; step 2 moves nothing.
    %   exact_max_nodes = 1 makes the exact search stop at its limit, so the
    %   GA runs, can't solve, and its conflicting movers stay at 150 MHz.

    properties
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = string(f.Folder);
            gmf = table(["S1"; "S2"; "S3"; "S4"], ["A"; "A"; "A"; "B"], ["A1"; "A1"; "A1"; "B1"], [1; 2; 3; 4], ...
                ["L1"; "L2"; "L3"; "L4"], [150; 150; 150; 500], ["XX"; "XX"; "XX"; "XX"], ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            writetable(gmf, fullfile(testCase.folder, "gmf.csv"));
            p = ["S1" "S2"; "S2" "S1"; "S1" "S3"; "S3" "S1"; "S2" "S3"; "S3" "S2"];
            lb = table(p(:, 1), p(:, 2), 6 * ones(6, 1), VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            writetable(lb, fullfile(testCase.folder, "lb.csv"));
            s = ["p1_move_family", "A"; "p1_from_lo_mhz", "100"; "p1_from_hi_mhz", "200"; "p1_to_lo_mhz", "200"; "p1_to_hi_mhz", "210"
                "p2_move_family", "B"; "p2_from_lo_mhz", "100"; "p2_from_hi_mhz", "200"; "p2_to_lo_mhz", "300"; "p2_to_hi_mhz", "400"
                "p1_search_order", "low_first"; "p2_search_order", "low_first"; "p1_optional_from_hi_mhz", "200"; "p2_optional_from_hi_mhz", "200"; "p1_avoid_below_mhz", "200"; "p2_avoid_below_mhz", "300"; "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"; "ga_fallback", "min_conflicts"];
            writetable(table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]), fullfile(testCase.folder, "settings.csv"));
        end
    end

    methods (Test)
        function gaConflictsAreKeptAndRunFinishes(testCase)
            d = testCase.folder;
            extra = table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_id", "to_lo_mhz", "to_hi_mhz"]);
            run_dir = retune_step3_staged_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "gmf.csv"), ...
                states="XX", settings_file=fullfile(d, "settings.csv"), step1_phase="p1", step2_phase="p2", ...
                extra_step1=extra, label="", soft_eval_file="", soft_mhz=0, out_root=d, exact_max_nodes=1);
            run_id = string(regexp(run_dir, "[^\\/]+$", "match"));
            C = readtable(fullfile(run_dir, "ga_conflicts_" + run_id + ".csv"), TextType="string");
            K = readtable(fullfile(run_dir, "kept_" + run_id + ".csv"), TextType="string");
            testCase.verifyGreaterThan(height(C), 0);                 % the GA left conflicts
            testCase.verifyTrue(all(C.separation_mhz < C.required_mhz));
            testCase.verifyGreaterThanOrEqual(height(K), 1);          % at least one mover kept
            testCase.verifyTrue(all(startsWith(K.core, "GA conflicts: ")));
            testCase.verifyTrue(all(ismember(K.radar_id, ["S1" "S2" "S3"])));
            testCase.verifyEqual(K.step, ones(height(K), 1));         % kept from step 1 (RT-02)
            % Plan: no plan moves all three, so at least one stays at 150 MHz;
            % movers are in 200-210 MHz and at least 6 MHz apart, checked from
            % the plan CSV, not the summary (RT-02).
            T = readtable(fullfile(run_dir, "plan_" + run_id + "_step1.csv"), TextType="string");
            T = T(ismember(T.radar_id, ["S1" "S2" "S3"]), :);
            testCase.verifyEqual(height(T), 3);
            mv = T.new_freq_mhz ~= 150;
            testCase.verifyGreaterThanOrEqual(nnz(~mv), 1);
            testCase.verifyTrue(all(T.new_freq_mhz(mv) >= 200 & T.new_freq_mhz(mv) <= 210));
            f = T.new_freq_mhz(mv);
            testCase.verifyTrue(numel(f) < 2 || abs(diff(f(1:2))) >= 6);
            testCase.verifyTrue(all(ismember(T.radar_id(~mv), K.radar_id)));
            % After the reinsert pass, at most one radar is left kept: two
            % fit (200 and 206 to 210), only the third can't.
            testCase.verifyEqual(height(K), 1);
            testCase.verifyEqual(nnz(mv), 2);
            summary = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(summary, "check step 1: all_pass true")));
            % Step 2 moves nothing: its check line reads as text, not <missing> (RT-03).
            testCase.verifyFalse(any(contains(summary, "<missing>") | ismissing(summary)));
            testCase.verifyTrue(isfile(fullfile(run_dir, "reinserted_" + run_id + ".csv")));
        end
    end
end
