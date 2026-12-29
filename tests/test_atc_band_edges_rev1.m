classdef test_atc_band_edges_rev1 < matlab.unittest.TestCase
    %TEST_ATC_BAND_EDGES_REV1 The ATC fundamental inside a band, and pairs that keep today's separation.
    %   Made-up curves and radars; expected values by hand. ASR-9 here is
    %   3 dB down 0.5 MHz each side, so inside 2801-2900 MHz its channels
    %   are 2802 (2801.5 rounded up) to 2899 (2899.5 rounded down).
    %     A1, A2  ATC site 1  2710, 2750 MHz (one radar; A2 retires)
    %     B1      ATC site 2  2790 MHz
    %     C1      ATC site 3  2800 MHz (leaves the band only under the rule)
    %     D1      ATC site 4  2850 MHz
    %     N1      NEXRAD site 5  2910 MHz

    properties
        tmp
        gmf
        lb
        ga
        curves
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
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            s = ["n1_move_family", "NEXRAD"; "n1_from_lo_mhz", "2700"; "n1_from_hi_mhz", "2800"; "n1_to_lo_mhz", "2800"; "n1_to_hi_mhz", "3000"
                "n2_move_family", "ATC"; "n2_from_lo_mhz", "2700"; "n2_from_hi_mhz", "2800"; "n2_to_lo_mhz", "2800"; "n2_to_hi_mhz", "2900"
                "n2_after", "n1"; "n1_search_order", "high_first"; "n2_search_order", "high_first"; "n1_optional_from_hi_mhz", "2800"
                "n2_optional_from_hi_mhz", "2800"; "n1_avoid_below_mhz", "2800"; "n2_avoid_below_mhz", "2810"; "raster_mhz", "1"
                "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"; "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
            testCase.ga = table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]);
            testCase.gmf = table(["A1"; "A2"; "B1"; "C1"; "D1"; "N1"], [repmat("ATC", 5, 1); "NEXRAD"], ...
                [repmat("ASR-9", 5, 1); "WSR-88D"], [1; 1; 2; 3; 4; 5], ["L1"; "L1"; "L2"; "L3"; "L4"; "L5"], ...
                [2710; 2750; 2790; 2800; 2850; 2910], repmat("XX", 6, 1), ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            testCase.lb = table(["A1"; "B1"; "D1"; "N1"], ["B1"; "A1"; "N1"; "D1"], [98; 90; 5; 5], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            c = ["ASR-9", "-10", "40"; "ASR-9", "-0.5", "3"; "ASR-9", "0", "0"; "ASR-9", "0.5", "3"; "ASR-9", "10", "40"
                "SKEW", "-2.2", "3"; "SKEW", "0", "0"; "SKEW", "1.2", "3"; "SKEW", "9", "30"; "SKEW", "-9", "30"
                "FLAT", "-4", "9"; "FLAT", "-1", "0"; "FLAT", "0", "0"; "FLAT", "1", "0"; "FLAT", "4", "9"
                "SHORT", "-1", "2"; "SHORT", "0", "0"; "SHORT", "1", "2"
                "WIDE", "-60", "3"; "WIDE", "0", "0"; "WIDE", "60", "3"];
            testCase.curves = table(c(:, 1), str2double(c(:, 2)), str2double(c(:, 3)), VariableNames=["radar_type", "delta_f_mhz", "attenuation_db"]);
        end
    end

    methods
        function f = settings(testCase, varargin)
            v = ["atc_family", "ATC"; "nexrad_family", "NEXRAD"; "single_freq_atc", "true"; "keep_rule", "lowest_in_band"
                "keep_band_mhz", "2700-2800"; "release_first", "true"; "move_all_atc", "false"; "add_nexrad_band_mhz", "2800-2900"
                "core_band_mhz", "2700-2800"; "waterfall", "true"; "waterfall_band_mhz", "2700-2900"; "atc_band_mhz", "2800-2900"
                "nexrad_band_mhz", "2800-3000"; "avoid_below_mhz", "2810"; "bonus_at_mhz", "2900"; "w_core", "1000000"
                "w_bonus", "1000"; "w_below", "1"; "hybrid", "false"; "w_core_hybrid", "1000000000"; "w_keep_hybrid", "200000"
                "step_order", "none"; "must_move_optional", "false"; "goal2", "guard_nex_top"; "nexrad_soft_top_mhz", "3000"
                "w2_atc_guard", "1000000000"; "w2_nexrad_above", "100000"; "w2_nexrad_mhz_above", "1"; "mode", "ordered"
                "seconds", "20"; "workers", "1"; "max_rounds", "50"
                "baseline", "nexrad_clear_single_move"; "nc_clear_ref_mhz", "2900"; "nc_nexrad_band_mhz", "2800-3100"
                "nc_nexrad_soft_top_mhz", "3020"; "nc_guard_thresholds_mhz", "2810;2820"
                "nc_floor_mhz", "2900"; "nc_keep_at_or_below_mhz", "3000"; "nc_stage_b_mode", "phased"
                reshape(string(varargin), 2, [])'];
            f = string(tempname(testCase.tmp)) + ".csv";
            writetable(table(v(:, 1), v(:, 2), VariableNames=["setting", "value"]), f);
        end

        function c = with_range(testCase, varargin)
            c = read_cpsat_settings_rev1([], testCase.settings(varargin{:}));
            c.atc_range = atc_channel_range_rev1([], testCase.curves, "ASR-9", c.atc_emission_band_mhz, c.atc_edge_att_db);
        end

        function [plan, txt, J, run_dir] = solve(testCase, varargin)
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            writetable(testCase.curves, fullfile(d, "tx_emission_masks_rev1.csv"));
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=testCase.settings(varargin{:}), ...
                step1_phase="n1", step2_phase="n2", out_root=string(tempname(d)), config_dir=d);
            [~, run] = fileparts(run_dir);
            plan = readtable(fullfile(run_dir, "plan_" + run + ".csv"), TextType="string");
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + run + ".json")));
        end
    end

    methods (Test)
        function settings_are_off_by_default(testCase)
            c = read_cpsat_settings_rev1([], testCase.settings());
            testCase.verifyTrue(all(isnan(c.atc_emission_band_mhz)));
            testCase.verifySize(c.todays_separation_pairs, [0 2]);
            testCase.verifyTrue(all(ismember(["atc_emission_band_mhz"; "atc_edge_att_db"; "todays_separation_pairs"], cpsat_optional_settings_rev1([]))));
        end

        function settings_are_read(testCase)
            c = read_cpsat_settings_rev1([], testCase.settings("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3", ...
                "todays_separation_pairs", "MC  1|MC  2; X 3|Y 4"));
            testCase.verifyEqual(c.atc_emission_band_mhz, [2801 2900]);
            testCase.verifyEqual(c.atc_edge_att_db, 3);
            testCase.verifyEqual(c.todays_separation_pairs, ["MC  1", "MC  2"; "X 3", "Y 4"]);   % spaces inside a serial stay
        end

        function bad_settings_stop(testCase)
            bad = {{"atc_emission_band_mhz", "2801-2900"}, ...                                  % no level
                {"atc_emission_band_mhz", "2900-2801", "atc_edge_att_db", "3"}, ...
                {"atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "0"}, ...
                {"todays_separation_pairs", "A1"}, {"todays_separation_pairs", "A1|A1"}, {"todays_separation_pairs", "A1|B1;B1|A1"}};
            for k = 1:numel(bad)
                testCase.verifyError(@() read_cpsat_settings_rev1([], testCase.settings(bad{k}{:})), "retune:cpsatSettings");
            end
        end

        function channel_range_by_hand(testCase)
            % SKEW: 2801 + 2.2 = 2803.2 -> 2804; 2900 - 1.2 = 2898.8 -> 2898.
            % FLAT: 0 dB to 1 MHz, 9 dB at 4 MHz: 3 dB at 2 MHz -> 2803, 2898.
            r = atc_channel_range_rev1([], testCase.curves, ["ASR-9"; "SKEW"; "FLAT"], [2801 2900], 3);
            testCase.verifyEqual(r.radar_type, ["ASR-9"; "SKEW"; "FLAT"]);
            testCase.verifyEqual([r.lo_mhz r.hi_mhz], [2802 2899; 2804 2898; 2803 2898]);
            testCase.verifyEqual([r.half_lo_mhz r.half_hi_mhz], [0.5 0.5; 2.2 1.2; 2 2], AbsTol=1e-12);
        end

        function a_whole_mhz_edge_keeps_its_channel(testCase)
            % FLAT at 3 dB is 2 MHz wide each side: 2803 exactly, not 2804.
            r = atc_channel_range_rev1([], testCase.curves, "FLAT", [2801 2900], 3);
            testCase.verifyEqual(r.lo_mhz, 2803);
        end

        function channel_range_stops(testCase)
            f = @(t) atc_channel_range_rev1([], testCase.curves, t, [2801 2900], 3);
            testCase.verifyError(@() f("NONE"), "retune:atcBandEdge");      % no curve
            testCase.verifyError(@() f("SHORT"), "retune:atcBandEdge");     % curve ends at 2 dB
            testCase.verifyError(@() f("WIDE"), "retune:atcBandEdge");      % 120 MHz wide: no channel
        end

        function records_use_the_range(testCase)
            % Core (must leave): A1 and B1 below 2800, and C1 at 2800, which
            % is below 2802. D1 (2850) is inside its range. NEXRAD unchanged.
            c = testCase.with_range("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3");
            P = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, c);
            at = @(id) find(R.record_id == id);
            testCase.verifyEqual(sort(R.record_id(m.core))', ["A1", "B1", "C1"]);
            % One record (C1) is only over the edge, so a record in 2700-2800
            % weighs 1e6 * (1 + 1): more than every edge-only record together.
            testCase.verifyEqual(R.w_move([at("A1") at("B1") at("C1") at("D1")])', [2e6 2e6 1e6 0]);
            testCase.verifyEqual(R.record_id(m.edge_only), "C1");
            testCase.verifyEqual([R.cand_lo_mhz(m.atc) R.cand_hi_mhz(m.atc)], repmat([2802 2899], 4, 1));
        end

        function a_radar_inside_on_a_half_channel_may_stay(testCase)
            % D1 at 2801.5: edges 2801.0 and 2802.0, inside, though its
            % lowest whole channel is 2802. At 2801.4 the edge is 2800.9.
            c = testCase.with_range("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3");
            for f = [2801.5 2801.4]
                testCase.gmf.gmf_freq_mhz(5) = f;
                P = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c, "n1", "n2");
                [R, m] = cpsat_records_rev1([], P, c);
                testCase.verifyEqual(m.core(R.record_id == "D1"), f == 2801.4);
            end
        end

        function a_radar_in_the_band_isnt_traded_for_one_at_its_edge(testCase)
            % A1 (2710) and C1 (2800) need 98 MHz and only one can leave
            % (97 MHz of channels): A1 leaves, C1 stays on 2800.
            testCase.lb = table(["A1"; "C1"], ["C1"; "A1"], [98; 98], VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            [plan, txt, J] = testCase.solve("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3");
            f = @(id) plan.new_freq_mhz(plan.radar_id == id);
            testCase.verifyGreaterThanOrEqual(f("A1"), 2898);
            testCase.verifyEqual(f("C1"), 2800);
            testCase.verifyEqual([J.core_edge_total, J.core_edge_left], [1 1]);
            testCase.verifyTrue(any(contains(txt, "2700-2800 MHz: 2 core records, 0 left") & contains(txt, "band edge only: 1, 1 left")));
        end

        function an_atc_on_the_top_edge_must_leave(testCase)
            % 2900 MHz is outside the waterfall band [2700, 2900), so without
            % the rule D1 would stay there.
            testCase.gmf.gmf_freq_mhz(5) = 2900;
            c = testCase.with_range("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3");
            P = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, c);
            d = R.record_id == "D1";
            testCase.verifyTrue(m.core(d) && m.mv(d));
            testCase.verifyGreaterThan(R.step(d), 0);
        end

        function without_the_rule_nothing_changes(testCase)
            c = read_cpsat_settings_rev1([], testCase.settings());
            P = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, c);
            testCase.verifyEqual(sort(R.record_id(m.core))', ["A1", "B1"]);
            testCase.verifyEqual([R.cand_lo_mhz(m.atc) R.cand_hi_mhz(m.atc)], repmat([2800 2900], 4, 1));
        end

        function listed_pairs_take_todays_separation(testCase)
            % Radars 1 (2710, 2750) and 2 (2790) are 40 MHz apart at the
            % closest, retired A2 included. Naming A2 names radar 1.
            for p = ["A1|B1", "B1|A2"]
                c = read_cpsat_settings_rev1([], testCase.settings("todays_separation_pairs", p));
                [~, E, info] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c, "n1", "n2");
                ab = E.tx == "A1" & E.rx == "B1"; ba = E.tx == "B1" & E.rx == "A1";
                testCase.verifyEqual([E.required_mhz(ab) E.required_mhz(ba) E.required_lb_mhz(ab)], [40 40 98]);
                testCase.verifyEqual(E.required_mhz(E.tx == "D1"), 5);
                testCase.verifyEqual(info.n_listed_rows, 2);
            end
        end

        function a_listed_pair_never_gets_more(testCase)
            % D1 and N1 are 60 MHz apart today and need 5: stays 5.
            c = read_cpsat_settings_rev1([], testCase.settings("todays_separation_pairs", "D1|N1"));
            [~, E, info] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c, "n1", "n2");
            testCase.verifyEqual(E.required_mhz(E.tx == "D1"), 5);
            testCase.verifyEqual(info.n_listed_rows, 0);
        end

        function listed_pairs_that_cant_be_used_stop(testCase)
            f = @(p) cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, ...
                read_cpsat_settings_rev1([], testCase.settings("todays_separation_pairs", p)), "n1", "n2");
            testCase.verifyError(@() f("A1|ZZ"), "retune:cpsatProblem");    % one record unknown
            testCase.verifyError(@() f("A1|A2"), "retune:cpsatProblem");    % one radar
            testCase.gmf.gmf_freq_mhz(3) = 2750;                             % B1 shares A2's channel: today's separation is 0
            f = @(p) cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, ...
                read_cpsat_settings_rev1([], testCase.settings("todays_separation_pairs", p)), "n1", "n2");
            testCase.verifyError(@() f("A1|B1"), "retune:cpsatProblem");
        end

        function listed_pairs_outside_the_run_are_skipped(testCase)
            % Records X, Y, Z in the step 1 table; the run has X and Y.
            p = ["X  1", "Y 1"; "Y 1", "Z 1"];
            [q, skipped] = listed_pairs_in_run_rev1([], p, ["X  1"; "Y 1"; "Z 1"], ["X  1"; "Y 1"], "retune:cpsatStep3");
            testCase.verifyEqual(q, p(1, :));
            testCase.verifyEqual(skipped, p(2, :));
            % An id that isn't in the step 1 table (one space lost) stops.
            testCase.verifyError(@() listed_pairs_in_run_rev1([], ["X 1", "Y 1"], ["X  1"; "Y 1"], ["X  1"; "Y 1"], "retune:cpsatStep3"), "retune:cpsatStep3");
            q = listed_pairs_in_run_rev1([], strings(0, 2), "A", "A", "retune:cpsatStep3");
            testCase.verifySize(q, [0 2]);
        end

        function the_solve_stops_on_a_mistyped_pair(testCase)
            testCase.verifyError(@() testCase.solve("todays_separation_pairs", "A1|ZZ"), "retune:cpsatStep3");
            testCase.verifyError(@() testCase.solve("todays_separation_pairs", "YY|ZZ"), "retune:cpsatStep3");
        end

        function the_edge_rule_needs_released_records_gone(testCase)
            f = testCase.settings("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3");
            T = readlines(f);
            T(startsWith(T, "release_first")) = "release_first,false";
            writelines(T, f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function the_edge_check_stops_a_bad_plan(testCase)
            % R1 at 2801 is outside. Fine if it's a radar left in place; a stop if not.
            P = table(["R1"; "R2"], ["ASR-9"; "ASR-9"], [2801; 2850], VariableNames=["radar_id", "radar_type", "final_freq_mhz"]);
            V = check_atc_edges_rev1([], P, testCase.curves, [2801 2900], 3, "R1");
            testCase.verifyEqual(V.inside', [false true]);
            testCase.verifyError(@() check_atc_edges_rev1([], P, testCase.curves, [2801 2900], 3, "R2"), "retune:cpsatStep3");
            testCase.verifyError(@() check_atc_edges_rev1([], P, testCase.curves, [2801 2900], 3, strings(0, 1)), "retune:cpsatStep3");
        end

        function the_edge_check_uses_the_curve(testCase)
            % ASR-9 at 2801: at 2801 (offset 0) 0 dB, needs 3: outside. At
            % 2802 the edge is 1 MHz off (over 3 dB) and at 2899 too: inside.
            % 2900: outside. A radar left at 2710: outside. SKEW at 2803 is
            % 2 MHz off 2801 (2.7 dB): outside; at 2804, inside.
            t = ["ASR-9"; "ASR-9"; "ASR-9"; "ASR-9"; "ASR-9"; "SKEW"; "SKEW"; "ASR-9"];
            f = [2801; 2802; 2899; 2900; 2710; 2803; 2804; NaN];
            V = check_atc_edges_rev1([], table("R" + (1:8)', t, f, VariableNames=["radar_id", "radar_type", "final_freq_mhz"]), ...
                testCase.curves, [2801 2900], 3, "R" + (1:8)');
            testCase.verifyEqual(V.radar_id', "R" + (1:7));      % the released record has no row
            testCase.verifyEqual(V.inside', [false true true false false false true]);
            testCase.verifyEqual([V.edge_lo_mhz(2) V.edge_hi_mhz(2)], [2801.5 2802.5], AbsTol=1e-12);
        end

        function one_radar_cant_leave(testCase)
            % A1 and B1 need 98 MHz, and ASR-9 channels span 2802 to 2899,
            % 97 MHz: one of the two stays. C1 leaves.
            [plan, txt, J] = testCase.solve("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3");
            left = plan.core == 1 & plan.new_freq_mhz == plan.current_freq_mhz;
            testCase.verifyEqual([nnz(plan.core) nnz(left)], [3 1]);
            testCase.verifyTrue(ismember(plan.radar_id(left), ["A1", "B1"]));
            on = plan.family == "ATC" & ~left;
            testCase.verifyTrue(all(plan.new_freq_mhz(on) >= 2802 & plan.new_freq_mhz(on) <= 2899));
            testCase.verifyEqual(J.atc_outside_band, 1);
            testCase.verifyTrue(any(contains(txt, "ATC emission band") & contains(txt, "outside: 1")));
        end

        function a_listed_pair_lets_every_radar_leave(testCase)
            [plan, txt, J, run_dir] = testCase.solve("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3", ...
                "todays_separation_pairs", "A1|B1");
            f = @(id) plan.new_freq_mhz(plan.radar_id == id);
            testCase.verifyEqual(nnz(plan.core == 1 & plan.new_freq_mhz == plan.current_freq_mhz), 0);
            testCase.verifyGreaterThanOrEqual(abs(f("A1") - f("B1")), 40);
            testCase.verifyEqual(J.atc_outside_band, 0);
            testCase.verifyTrue(any(contains(txt, "pairs kept at today's separation: A1|B1")));
            [~, run] = fileparts(run_dir);
            V = readtable(fullfile(run_dir, "atc_edges_" + run + ".csv"), TextType="string");
            testCase.verifyEqual(height(V), 4);
            testCase.verifyTrue(all(V.edge_lo_mhz >= 2801 & V.edge_hi_mhz <= 2900));
            testCase.verifyEqual(plan.edge_lo_mhz(plan.radar_id == "A1"), f("A1") - 0.5, AbsTol=1e-9);
            testCase.verifyTrue(isnan(plan.edge_lo_mhz(plan.radar_id == "N1")));
        end

        function without_the_rule_the_solve_reports_no_edges(testCase)
            [plan, txt, J] = testCase.solve();
            testCase.verifyFalse(ismember("edge_lo_mhz", string(plan.Properties.VariableNames)));
            testCase.verifyFalse(any(contains(txt, "ATC emission band")));
            testCase.verifyEmpty(J.atc_outside_band);     % NaN is null in JSON
            testCase.verifyEqual(plan.new_freq_mhz(plan.radar_id == "C1") >= 2800, true);
        end

        function the_rule_needs_the_curves(testCase)
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv")); writetable(testCase.lb, fullfile(d, "lb.csv")); writetable(testCase.ga, fullfile(d, "ga.csv"));
            testCase.verifyError(@() retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=testCase.settings("atc_emission_band_mhz", "2801-2900", "atc_edge_att_db", "3"), ...
                step1_phase="n1", step2_phase="n2", out_root=d), "retune:cpsatStep3");
        end
    end
end
