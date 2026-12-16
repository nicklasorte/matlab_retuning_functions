classdef test_step3_ga_keep_group_rev1 < matlab.unittest.TestCase
    % Red team RT-02 (December 15, 2026; from the reviewer's draft): when the GA leaves conflicts, every
    % record of a conflicting mover's radar (radar_group) is kept, not only
    % the conflicting record. Same planted-infeasible laydown as
    % test_step3_keeps_ga_conflicts_rev1, but each radar has two records
    % (S1/S1b, S2/S2b, S3/S3b at one site each); only the S1-S3 records have
    % separations, so the b records are never a conflicting end.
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
            id = ["S1"; "S2"; "S3"; "S1b"; "S2b"; "S3b"; "S4"];
            gmf = table(id, ["A"; "A"; "A"; "A"; "A"; "A"; "B"], ["A1"; "A1"; "A1"; "A1"; "A1"; "A1"; "B1"], ...
                [1; 2; 3; 1; 2; 3; 4], ["L1"; "L2"; "L3"; "L1"; "L2"; "L3"; "L4"], [150; 150; 150; 160; 160; 160; 500], ...
                repmat("XX", 7, 1), VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            writetable(gmf, fullfile(testCase.folder, "gmf.csv"));
            p = ["S1" "S2"; "S2" "S1"; "S1" "S3"; "S3" "S1"; "S2" "S3"; "S3" "S2"];
            lb = table(p(:, 1), p(:, 2), 6 * ones(6, 1), VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            writetable(lb, fullfile(testCase.folder, "lb.csv"));
            s = ["p1_move_family", "A"; "p1_from_lo_mhz", "100"; "p1_from_hi_mhz", "200"; "p1_to_lo_mhz", "200"; "p1_to_hi_mhz", "210"
                "p2_move_family", "B"; "p2_from_lo_mhz", "100"; "p2_from_hi_mhz", "200"; "p2_to_lo_mhz", "300"; "p2_to_hi_mhz", "400"
                "p1_search_order", "low_first"; "p2_search_order", "low_first"; "p1_optional_from_hi_mhz", "200"; "p2_optional_from_hi_mhz", "200"
                "p1_avoid_below_mhz", "200"; "p2_avoid_below_mhz", "300"; "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"; "ga_fallback", "min_conflicts"];
            writetable(table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]), fullfile(testCase.folder, "settings.csv"));
        end
    end
    methods (Test)
        function wholeRadarIsKept(testCase)
            d = testCase.folder;
            extra = table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_id", "to_lo_mhz", "to_hi_mhz"]);
            run_dir = retune_step3_staged_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "gmf.csv"), ...
                states="XX", settings_file=fullfile(d, "settings.csv"), step1_phase="p1", step2_phase="p2", ...
                extra_step1=extra, label="", soft_eval_file="", soft_mhz=0, out_root=d, exact_max_nodes=1);
            run_id = string(regexp(run_dir, "[^\\/]+$", "match"));
            C = readtable(fullfile(run_dir, "ga_conflicts_" + run_id + ".csv"), TextType="string");
            K = readtable(fullfile(run_dir, "kept_" + run_id + ".csv"), TextType="string");
            Rn = readtable(fullfile(run_dir, "reinserted_" + run_id + ".csv"), TextType="string");
            testCase.assumeGreaterThan(height(C), 0);                 % the GA left conflicts
            held = [K.radar_id; Rn.radar_id];
            ends = unique([C.radar_a; C.radar_b]);
            ends = ends(ismember(ends, ["S1" "S2" "S3"]));
            % Expected by hand: each conflicting record's partner (S1 -> S1b) was kept too,
            % so it is listed as kept or as reinserted.
            testCase.verifyTrue(all(ismember(ends + "b", held)), "partner records of conflicting movers were not kept");
        end
    end
end
