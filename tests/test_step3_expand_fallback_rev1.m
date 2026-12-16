classdef test_step3_expand_fallback_rev1 < matlab.unittest.TestCase
    %TEST_STEP3_EXPAND_FALLBACK_REV1 GA fallback = expanding-node GA (Nick,
    %   December 15, 2026: "Swap the pipeline fallback to the expanding
    %   node"), heaviest-component order, keep-stuck. Same planted-infeasible
    %   laydown as test_step3_keeps_ga_conflicts_rev1: S1, S2, S3 need 6 MHz
    %   from each other in 200-210 MHz (11 channels), so one of the three
    %   can't move. Expected by hand: the GA keeps one radar (core
    %   "GA keep-stuck: ..."), the other two move at least 6 MHz apart,
    %   no GA-conflict rows, step 1 check passes.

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
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"; "ga_fallback", "expand"
                "expand_pop_size", "8"; "expand_max_pop_size", "16"; "expand_max_iter", "50"; "expand_max_num_no_change", "10"];
            writetable(table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]), fullfile(testCase.folder, "settings.csv"));
        end
    end

    methods (Test)
        function expandFallbackKeepsAndFinishes(testCase)
            d = testCase.folder;
            extra = table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_id", "to_lo_mhz", "to_hi_mhz"]);
            run_dir = retune_step3_staged_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "gmf.csv"), ...
                states="XX", settings_file=fullfile(d, "settings.csv"), step1_phase="p1", step2_phase="p2", ...
                extra_step1=extra, label="", soft_eval_file="", soft_mhz=0, out_root=d, exact_max_nodes=1);
            run_id = string(regexp(run_dir, "[^\\/]+$", "match"));
            C = readtable(fullfile(run_dir, "ga_conflicts_" + run_id + ".csv"), TextType="string");
            K = readtable(fullfile(run_dir, "kept_" + run_id + ".csv"), TextType="string");
            testCase.verifyEqual(height(C), 0);                       % keep-stuck leaves no conflicts
            testCase.verifyEqual(height(K), 1);                       % one radar can't move
            testCase.verifyTrue(startsWith(K.core, "GA keep-stuck: "));
            testCase.verifyTrue(ismember(K.radar_id, ["S1" "S2" "S3"]));
            T = readtable(fullfile(run_dir, "plan_" + run_id + "_step1.csv"), TextType="string");
            T = T(ismember(T.radar_id, ["S1" "S2" "S3"]), :);
            mv = T.new_freq_mhz ~= 150;
            testCase.verifyEqual(nnz(mv), 2);
            f = T.new_freq_mhz(mv);
            testCase.verifyGreaterThanOrEqual(abs(f(1) - f(2)), 6);
            testCase.verifyTrue(all(f >= 200 & f <= 210));
            summary = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(summary, "check step 1: all_pass true")));
            testCase.verifyTrue(any(contains(summary, "expand")));
        end
    end
end
