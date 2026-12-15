classdef test_step3_optional_movers_rev1 < matlab.unittest.TestCase
    %TEST_STEP3_OPTIONAL_MOVERS_REV1 Optional movers give way first (Nick,
    %   December 15, 2026: pull NEXRAD and ATC out of 2800-2810 MHz only if
    %   the others still find a home out of 2700-2800 MHz). Made-up radars:
    %     S1, S2  family A at 150 MHz: core movers (from 100-200 MHz)
    %     S3      family A at 230 MHz: optional mover (200-240 MHz)
    %     S4      family B at 500 MHz: step 2 moves nothing
    %   All three family A radars move into 200-210 MHz and every pair needs
    %   6 MHz: three need 12 MHz, so no plan moves all three. Keeping S3 at
    %   230 MHz leaves room for S1 and S2 (6 MHz apart, far from 230 MHz).
    %   So S3, the optional mover, stays; the core movers both move. The
    %   reinsert pass can't fit S3 back (S1 and S2 take 210 and 204, high
    %   first, and 198 isn't a channel).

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
                ["L1"; "L2"; "L3"; "L4"], [150; 150; 230; 500], ["XX"; "XX"; "XX"; "XX"], ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            writetable(gmf, fullfile(testCase.folder, "gmf.csv"));
            p = ["S1" "S2"; "S2" "S1"; "S1" "S3"; "S3" "S1"; "S2" "S3"; "S3" "S2"];
            lb = table(p(:, 1), p(:, 2), 6 * ones(6, 1), VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            writetable(lb, fullfile(testCase.folder, "lb.csv"));
            s = ["p1_move_family", "A"; "p1_from_lo_mhz", "100"; "p1_from_hi_mhz", "200"; "p1_to_lo_mhz", "200"; "p1_to_hi_mhz", "210"
                "p1_optional_from_hi_mhz", "240"; "p1_avoid_below_mhz", "200"; "p1_search_order", "high_first"
                "p2_move_family", "B"; "p2_from_lo_mhz", "100"; "p2_from_hi_mhz", "200"; "p2_to_lo_mhz", "300"; "p2_to_hi_mhz", "400"
                "p2_optional_from_hi_mhz", "200"; "p2_avoid_below_mhz", "300"; "p2_search_order", "high_first"
                "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
            writetable(table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]), fullfile(testCase.folder, "settings.csv"));
        end
    end

    methods (Test)
        function optionalMoverStaysCoreMoversMove(testCase)
            d = testCase.folder;
            extra = table(strings(0, 1), zeros(0, 1), zeros(0, 1), VariableNames=["radar_id", "to_lo_mhz", "to_hi_mhz"]);
            run_dir = retune_step3_staged_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "gmf.csv"), ...
                states="XX", settings_file=fullfile(d, "settings.csv"), step1_phase="p1", step2_phase="p2", ...
                extra_step1=extra, label="", soft_eval_file="", soft_mhz=0, out_root=d);
            run_id = string(regexp(run_dir, "[^\\/]+$", "match"));
            K = readtable(fullfile(run_dir, "kept_" + run_id + ".csv"), TextType="string");
            T = readtable(fullfile(run_dir, "plan_" + run_id + "_step1.csv"), TextType="string");
            testCase.verifyEqual(K.radar_id, "S3");
            testCase.verifyEqual(logical(K.optional), true);
            f = T.new_freq_mhz(ismember(T.radar_id, ["S1" "S2"]));
            testCase.verifyEqual(sort(f, "descend"), [210; 204]);    % high first, 6 MHz apart
            testCase.verifyEqual(T.new_freq_mhz(T.radar_id == "S3"), 230);
        end

        function keepPreferenceHelper(testCase)
            % Among radars to keep, optional ones go first; if none is
            % optional, all of them are kept.
            testCase.verifyEqual(prefer_optional_rev1([], ["A"; "B"; "C"], ["B"; "X"]), "B");
            testCase.verifyEqual(prefer_optional_rev1([], ["A"; "C"], ["B"; "X"]), ["A"; "C"]);
        end
    end
end
