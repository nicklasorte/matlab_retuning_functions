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
                "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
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
            % The plan passes its own check: at most two of the three radars
            % move, 6 MHz apart, and kept radars stay at 150 MHz.
            summary = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(summary, "check step 1: all_pass true")));
        end
    end
end
