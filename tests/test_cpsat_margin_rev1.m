classdef test_cpsat_margin_rev1 < matlab.unittest.TestCase
    %TEST_CPSAT_MARGIN_REV1 Best-effort margin pairs: rows, check, and the step 3 solve.
    %   Made-up records and link budgets only. Expected values are worked
    %   out by hand in the comments.

    properties
        tmp
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_tmp(testCase)
            testCase.tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
        end
    end

    methods (Test)
        function marginSettingsAreReadAtZeroMargin(testCase)
            % A scenario row can set margin_mhz above 0 while this sheet has 0
            % (Nick, December 18, 2026): the sheet's margin_case, margin_w and
            % margin_rank still reach the scenario. Expected by hand: the
            % three values written below, and margin_mhz stays 0.
            f = write_settings(testCase.tmp, ["margin_mhz", "0"; "margin_case", "strict"; "margin_w", "2"; "margin_rank", "before_floor"]);
            c = read_cpsat_settings_rev1([], f);
            testCase.verifyEqual(c.margin_mhz, 0);
            testCase.verifyEqual([c.margin_case c.margin_rank], ["strict" "before_floor"]);
            testCase.verifyEqual(c.margin_w, 2);
            % No margin rows at all: the defaults stay.
            g = write_settings(testCase.tmp, strings(0, 2));
            d = read_cpsat_settings_rev1([], g);
            testCase.verifyEqual([d.margin_mhz, strlength(d.margin_case)], [0 0]);
        end

        function rowsPickPairsAtZeroThatTheStricterListFlags(testCase)
            % P: A1, A2 (one radar), B1 movers (ATC); N1 mover (NEXRAD);
            % F1 (ATC) and F2 (NEXRAD) at step 0 here. E: A1-B1 20 MHz.
            % Stricter list (calculated): A1-B1 30 (hard row: out),
            % A1-N1 5 and N1-A1 0 (margin, stage B, calc 5), B1-F1 NaN
            % (margin, stage A, calc NaN), F1-F2 3 (margin, stage B,
            % calc 3: step 0 in P doesn't mean the records can't move, since
            % the waterfall and stage A make movers later; red team
            % 2026-12-17 RT-01), A1-A2 4 (one radar: out), B1-N1 0 and
            % N1-B1 0 (not flagged).
            P = table(["A1"; "A2"; "B1"; "N1"; "F1"; "F2"], ["ATC"; "ATC"; "ATC"; "NEXRAD"; "ATC"; "NEXRAD"], ...
                [1; 1; 2; 3; 4; 5], [2; 2; 2; 1; 0; 0], [2710; 2750; 2780; 2760; 2850; 2990], ...
                VariableNames=["radar_id", "family", "radar_group", "step", "current_freq_mhz"]);
            E = table("A1", "B1", 20, VariableNames=["tx", "rx", "required_mhz"]);
            f = fullfile(testCase.tmp, "ev.csv");
            writetable(table(["A1"; "A1"; "N1"; "B1"; "F1"; "A1"; "B1"; "N1"], ["B1"; "N1"; "A1"; "F1"; "F2"; "A2"; "N1"; "B1"], ...
                [30; 5; 0; NaN; 3; 4; 0; 0], VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), f);
            M = cpsat_margin_rows_rev1([], P, E, f, 1, 1, "NEXRAD");
            M = sortrows(M, "a");
            testCase.verifyEqual(M.a, ["A1"; "B1"; "F1"]);
            testCase.verifyEqual(M.b, ["N1"; "F1"; "F2"]);
            testCase.verifyEqual(M.stage, ["B"; "A"; "B"]);
            testCase.verifyEqual(M.calc_mhz, [5; NaN; 3]);
            testCase.verifyEqual(M.soft_mhz, [1; 1; 1]);
        end

        function missingListStops(testCase)
            P = table("A1", "ATC", 1, 1, 2700, VariableNames=["radar_id", "family", "radar_group", "step", "current_freq_mhz"]);
            E = table(strings(0, 1), strings(0, 1), zeros(0, 1), VariableNames=["tx", "rx", "required_mhz"]);
            testCase.verifyError(@() cpsat_margin_rows_rev1([], P, E, fullfile(testCase.tmp, "none.csv"), 1, 1, "NEXRAD"), ...
                "retune:cpsatMargin");
        end

        function checkCountsEndAndSwitch(testCase)
            % Pairs (soft 1 MHz), by hand:
            % 1 x1 first (seq 1) to 2800 while y1 (seq 2) is still on 2800:
            %   end 2800 vs 2850 apart, switch fails -> met_end 1, switch 0.
            % 2 x2 (seq 2) to 2900 after y2 (seq 1) left 2900 for 2950:
            %   x2 needn't clear y2's old channel -> met.
            % 3 x3 and y3 one seq (5): x3 2700->2900, y3 2900->2950:
            %   x3's new on y3's current -> switch 0.
            % 4 x4 2800 stays, y4 moves 2700->2800.5: end gap 0.5 < 1 and
            %   y4's new is 0.5 from x4's current -> both 0.
            % 5 x5 released: met.
            plan = table(["x1"; "y1"; "x2"; "y2"; "x3"; "y3"; "x4"; "y4"; "x5"; "y5"], ...
                [2700; 2800; 2700; 2900; 2700; 2900; 2800; 2700; 2700; 2800], ...
                [2800; 2850; 2900; 2950; 2900; 2950; 2800; 2800.5; 2800; 2800], ...
                [1; 1; 1; 1; 1; 1; 0; 1; 0; 0], [0; 0; 0; 0; 0; 0; 0; 0; 1; 0], [1; 2; 2; 1; 5; 5; NaN; 3; NaN; NaN], ...
                VariableNames=["radar_id", "current_freq_mhz", "new_freq_mhz", "moved", "released", "switch_seq"]);
            M = table(["x1"; "x2"; "x3"; "x4"; "x5"], ["y1"; "y2"; "y3"; "y4"; "y5"], ones(5, 1), ...
                VariableNames=["a", "b", "soft_mhz"]);
            M = check_margin_pairs_rev1([], plan, M);
            testCase.verifyEqual(M.met_end, [true; true; true; false; true]);
            testCase.verifyEqual(M.met_switch, [false; true; false; false; true]);
            testCase.verifyEqual(M.met, [false; true; false; false; true]);
            testCase.verifyEqual(M.end_gap_mhz(4), 0.5);
        end

        function scenarioCeilingAndAddedMargin(testCase)
            % Rows (required, calculated, today, capped at ceiling, capped
            % at GMF), ceiling 60, add 2, no working 300. By hand:
            % r1 100 (calc 150, ceiling-capped) -> min(150, 60) = 60 + 2 = 62
            % r2 100 (calc 150, both capped, today 40) -> 40 + 2 = 42
            % r3 30 (not capped) -> 30 + 2 = 32
            % r4 100 (calc NaN, ceiling-capped) -> 300 -> 60 + 2 = 62
            % r5 0 -> 0
            lb = table([100; 100; 30; 100; 0], [150; 150; 30; NaN; 0], [90; 40; 90; 90; 90], ...
                ["1"; "1"; "0"; "1"; "0"], ["0"; "1"; "0"; "0"; "0"], ...
                VariableNames=["delta_f_required_mhz", "delta_f_calculated_mhz", "delta_f_current_mhz", ...
                "capped_at_ceiling", "capped_at_gmf"]);
            out = scenario_link_budget_rev1([], lb, struct(ceiling_mhz=60, add_mhz=2, no_working_mhz=300));
            testCase.verifyEqual(out.delta_f_required_mhz, [62; 42; 32; 62; 0]);
            testCase.verifyError(@() scenario_link_budget_rev1([], lb, struct(ceiling_mhz=60, add_mhz=0, no_working_mhz=NaN)), ...
                "retune:scenarios");
        end

        function settingsReadTheMargin(testCase)
            f = write_settings(testCase.tmp, ["margin_mhz", "1"; "margin_case", "strict"; "margin_rank", "before_floor"]);
            c = read_cpsat_settings_rev1([], f);
            testCase.verifyEqual([c.margin_mhz c.margin_w], [1 1]);
            testCase.verifyEqual([c.margin_case c.margin_rank], ["strict" "before_floor"]);
            f = write_settings(testCase.tmp, ["margin_mhz", "1"]);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");    % no margin_case
            f = write_settings(testCase.tmp, strings(0, 2));
            c = read_cpsat_settings_rev1([], f);
            testCase.verifyEqual(c.margin_mhz, 0);
        end

        function stepThreeMeetsTheMargin(testCase)
            % Standard baseline, mode ordered. B1 (ATC, 2850 today, may move
            % in the waterfall) and N1 (NEXRAD mover) have no hard row; the
            % stricter list flags B1-N1 (calc 5). Room for both 1 MHz apart:
            % one margin pair, stage B, met at the end and during the switch.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            [gmf, lb, ga] = fixture();
            writetable(gmf, fullfile(d, "clean.csv"));
            writetable(lb, fullfile(d, "lb.csv"));
            writetable(ga, fullfile(d, "ga.csv"));
            ev = fullfile(d, "ev.csv");
            writetable(table(["B1"; "N1"], ["N1"; "B1"], [5; 0], VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), ev);
            cf = write_settings(d, ["margin_mhz", "1"; "margin_case", "strict"]);
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=cf, step1_phase="n1", step2_phase="n2", out_root=d, ...
                margin_eval_file=ev);
            [~, rid] = fileparts(run_dir);
            M = readtable(fullfile(run_dir, "margin_" + rid + ".csv"), TextType="string");
            testCase.verifyEqual(height(M), 1);
            testCase.verifyEqual(double(M.met), 1);
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "margin 1 MHz") & contains(txt, "1 pairs")));
            testCase.verifyError(@() retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=cf, step1_phase="n1", step2_phase="n2", out_root=d), ...
                "retune:cpsatStep3");    % margin on, no list
        end
    end
end

function [gmf, lb, ga] = fixture()
% The made-up laydown of test_cpsat_step3_rev1.
s = ["n1_move_family", "NEXRAD"; "n1_from_lo_mhz", "2700"; "n1_from_hi_mhz", "2800"; "n1_to_lo_mhz", "2800"; "n1_to_hi_mhz", "3000"
    "n2_move_family", "ATC"; "n2_from_lo_mhz", "2700"; "n2_from_hi_mhz", "2800"; "n2_to_lo_mhz", "2800"; "n2_to_hi_mhz", "2900"
    "n2_after", "n1"; "n1_search_order", "high_first"; "n2_search_order", "high_first"; "n1_optional_from_hi_mhz", "2800"
    "n2_optional_from_hi_mhz", "2800"; "n1_avoid_below_mhz", "2800"; "n2_avoid_below_mhz", "2810"; "raster_mhz", "1"
    "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"; "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
ga = table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]);
gmf = table(["A1"; "A2"; "B1"; "N1"; "N2"], ["ATC"; "ATC"; "ATC"; "NEXRAD"; "NEXRAD"], ...
    ["ASR-9"; "ASR-9"; "ASR-9"; "WSR-88D"; "WSR-88D"], [1; 1; 2; 3; 4], ["L1"; "L1"; "L2"; "L3"; "L4"], ...
    [2710; 2750; 2850; 2760; 2850], ["XX"; "XX"; "XX"; "XX"; "XX"], ...
    VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
lb = table(["A1"; "N1"; "A1"; "B1"; "A2"], ["N1"; "A1"; "B1"; "A1"; "N1"], [30; 30; 20; 20; 50], ...
    VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
end

function f = write_settings(d, extra)
% The CP-SAT settings of test_cpsat_step3_rev1 plus extra rows.
v = ["atc_family", "ATC"; "nexrad_family", "NEXRAD"; "single_freq_atc", "true"; "keep_rule", "lowest_in_band"
    "keep_band_mhz", "2700-2800"; "release_first", "true"; "move_all_atc", "false"; "add_nexrad_band_mhz", "2800-2900"
    "core_band_mhz", "2700-2800"; "waterfall", "true"; "waterfall_band_mhz", "2700-2900"; "atc_band_mhz", "2800-2900"
    "nexrad_band_mhz", "2800-3000"; "avoid_below_mhz", "2810"; "bonus_at_mhz", "2900"; "w_core", "1000000"
    "w_bonus", "1000"; "w_below", "1"; "hybrid", "false"; "w_core_hybrid", "1000000000"; "w_keep_hybrid", "200000"
    "step_order", "none"; "must_move_optional", "false"; "goal2", "guard_nex_top"; "nexrad_soft_top_mhz", "3000"
    "w2_atc_guard", "1000000000"; "w2_nexrad_above", "100000"; "w2_nexrad_mhz_above", "1"; "mode", "ordered"
    "seconds", "20"; "workers", "2"; "max_rounds", "50"];
v = [v; extra];
f = fullfile(d, "cpsat_" + string(java.util.UUID.randomUUID()) + ".csv");
writelines(["setting,value"; v(:, 1) + "," + v(:, 2)], f);
end
