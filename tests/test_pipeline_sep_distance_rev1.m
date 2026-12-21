classdef test_pipeline_sep_distance_rev1 < matlab.unittest.TestCase
    %TEST_PIPELINE_SEP_DISTANCE_REV1 With the sep_distance_* settings the
    %   pipeline runs stage 2h after the link budget (and the 2g cases) and
    %   writes step2/sep_distance/: one table per family pair with pairs and a summary,
    %   computed from the 2d evaluated list, with the margin pairs of the
    %   margin case (in_m10) at 1 MHz. The made-up laydown's numbers are
    %   checked against separation_by_distance_rev1 run directly on the
    %   same files, so the stage adds nothing of its own.

    properties
        work
        args
    end

    methods (TestMethodSetup)
        function setup_run(testCase)
            testCase.work = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            old = path;
            testCase.addTeardown(@path, old);
            L = retune_test_laydown_rev1(testCase, fullfile(testCase.work, "in"));
            w = warning("off", "mag_pair:equalRates");
            testCase.addTeardown(@warning, w);
            ext = fullfile(testCase.work, "ext");
            d = fullfile(testCase.work, "in", "deps.csv");
            lines = "name,url,ref,paths,purpose";
            for k = 1:height(L.deps)
                head = retune_head_commit_rev1(fullfile(L.root, L.deps.name(k)));
                g = fullfile(ext, L.deps.name(k), ".git");
                mkdir(g);
                writelines(head, fullfile(g, "HEAD"));
                lines(end+1, 1) = L.deps.name(k) + ",https://example.invalid/" + L.deps.name(k) + ".git," + ...
                    L.deps.ref(k) + ",.,made up"; %#ok<AGROW>
            end
            writelines(lines, d);
            in = fullfile(testCase.work, "in");
            ps = ["setting", "value"
                "separation_ceiling_mhz", "40"; "optional_in_db", "NaN"; "optional_separation_mhz", "1"
                "sync_off_axis_lo_deg", "100"; "sync_off_axis_hi_deg", "170"; "step1_phase", "p1"; "step2_phase", "p2"
                "unblock_phase", "p2"; "max_blocker_rounds", "1"; "blocker_radar_types", "WSR-88D"
                "blocker_band_phases", "NEXRAD=p1"; "whatif_bands_mhz", "2800-2900"; "dropped_margin_db", "20"
                "gain_el_step_deg", "0.5"; "gain_el_round_deg", "0.5"; "gain_el_pad_deg", "0.2"
                "nexrad_pattern", "roc_spec"; "gain_models", "ASR-9=asr9;ASR-11=asr11;WSR-88D=nexrad"
                "sync_radar_types", "ASR-9;ASR-11"; "sync_variant", "sync"; "sync_check_type", "ASR-11"
                "sync_check_dbi", "NaN"; "lb_in_kind", "made-up kind"; "lb_notes", "made-up note"
                "stop_after_step", "2"; "step3_engine", "cpsat"; "run_cases", "all"
                "sep_distance_pairs", "ATC>ATC;ATC>NEXRAD;NEXRAD>NEXRAD"; "sep_distance_bin_km", "25"; "sep_distance_max_km", "100"
                "sep_distance_pct", "100"; "sep_distance_ceiling_mhz", "40"; "sep_distance_unsolvable_mhz", "300"
                "sep_distance_margin_mhz", "1"];
            ga = ["setting", "value"
                "p1_move_family", "NEXRAD"; "p1_from_lo_mhz", "2700"; "p1_from_hi_mhz", "2800"
                "p1_to_lo_mhz", "2900"; "p1_to_hi_mhz", "3000"; "p1_search_order", "high_first"
                "p1_optional_from_hi_mhz", "2800"; "p1_avoid_below_mhz", "2900"
                "p2_move_family", "ATC"; "p2_from_lo_mhz", "2700"; "p2_from_hi_mhz", "2800"
                "p2_to_lo_mhz", "2800"; "p2_to_hi_mhz", "2900"; "p2_search_order", "high_first"
                "p2_optional_from_hi_mhz", "2800"; "p2_avoid_below_mhz", "2800"; "p2_after", "p1"
                "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
            v = ["atc_family", "ATC"; "nexrad_family", "NEXRAD"; "single_freq_atc", "true"; "keep_rule", "lowest_in_band"
                    "keep_band_mhz", "2700-2800"; "release_first", "true"; "move_all_atc", "false"; "add_nexrad_band_mhz", "2800-2900"
                    "core_band_mhz", "2700-2800"; "waterfall", "true"; "waterfall_band_mhz", "2700-2900"; "atc_band_mhz", "2800-2900"
                    "nexrad_band_mhz", "2800-3000"; "avoid_below_mhz", "2810"; "bonus_at_mhz", "2900"; "w_core", "1000000"
                    "w_bonus", "1000"; "w_below", "1"; "hybrid", "false"; "w_core_hybrid", "1000000000"; "w_keep_hybrid", "200000"
                    "step_order", "none"; "must_move_optional", "false"; "goal2", "guard_nex_top"; "nexrad_soft_top_mhz", "3000"
                    "w2_atc_guard", "1000000000"; "w2_nexrad_above", "100000"; "w2_nexrad_mhz_above", "1"; "mode", "ordered"
                    "seconds", "20"; "workers", "2"; "max_rounds", "50"
                "margin_mhz", "0"; "margin_case", "in_m10"];
            cases = ["case_id,itm_reliability_pct,mac_pct_nexrad_end,in_db,source,purpose"
                "base,20,99,,made up,criterion"
                "in_m10,20,99,-10,made up,screen"];
            scen = ["scenario,group,label,margin_mhz,margin_rank,source"
                "BASE,Baseline,made up,0,,made up"
                "BASE_MARGIN,Margin,made up,1,before_floor,made up"];
            f_ps = fullfile(in, "ps_m.csv"); f_ga = fullfile(in, "ga.csv");
            f_ca = fullfile(in, "cases.csv"); f_sc = fullfile(in, "scen.csv"); f_cp = fullfile(in, "cps.csv");
            f_li = fullfile(in, "limits.csv");
            writelines("record_id,forbid_lo_mhz,forbid_hi_mhz,source", f_li);
            writelines(ps(:, 1) + "," + ps(:, 2), f_ps);
            writelines(ga(:, 1) + "," + ga(:, 2), f_ga);
            writelines(cases, f_ca);
            writelines(scen, f_sc);
            writelines(["setting,value"; v(:, 1) + "," + v(:, 2)], f_cp);
            cfg = fullfile(L.config_dir, ["radar_systems"; "tx_emission_masks"; "rx_selectivity"; "pair_inputs"; ...
                "run_settings"; "gmf_equipment_map"] + "_rev1.csv");
            x = fullfile(in, "inputs_m.xlsx");
            pack_csvs_to_workbook_rev1([], [cfg; f_ga; f_ps; L.exclusion_csv; L.shared_csv; f_cp; f_ca; f_sc], ...
                ["radar_systems"; "tx_emission_masks"; "rx_selectivity"; "pair_inputs"; "run_settings"; ...
                "gmf_equipment_map"; "ga_settings"; "pipeline_settings"; "gmf_exclusions"; "gmf_shared_locations"; ...
                "cpsat_settings"; "link_budget_cases"; "scenarios"], x);
            testCase.args = {"gmf_xlsx", L.gmf_xlsx, "inputs_xlsx", x, "rev", 1, "states", "all", ...
                "work_root", testCase.work, "deps_csv", d, "use_pool", false, "code_folder", ext, ...
                "cache_dir", fullfile(testCase.work, "cache")};
        end
    end

    methods (Test)
        function stageWritesTables(testCase)
            retune_pipeline_rev1([], testCase.args{:});
            d2 = fullfile(testCase.work, "data", "rev1", "step2");
            dh = fullfile(d2, "sep_distance");
            S = readtable(fullfile(dh, "sep_distance_summary_rev1.csv"), TextType="string");
            % One NEXRAD record: NEXRAD>NEXRAD has no pairs and is skipped (logged).
            testCase.verifyEqual(unique(S.tx_family + ">" + S.rx_family)', ["ATC>ATC", "ATC>NEXRAD"]);
            testCase.verifyEqual(height(S), 2 * 5);              % bins 0:25:100, then 100 to Inf
            testCase.verifyTrue(isfile(fullfile(dh, "sep_distance_atc_to_atc_rev1.csv")));
            testCase.verifyTrue(isfile(fullfile(dh, "sep_distance_atc_to_atc_rev1.png")));
            testCase.verifyFalse(isfile(fullfile(dh, "sep_distance_nexrad_to_nexrad_rev1.csv")));
            testCase.verifyTrue(isfile(fullfile(d2, "stage_2h_sep_distance.csv")));
            testCase.verifyTrue(isfile(fullfile(dh, "sep_distance_compare_rev1.png")));   % every pair's line, no scatter
            % Same numbers as a direct call on the same files.
            ev = dir(fullfile(d2, "link_budget_*_evaluated.csv"));
            testCase.assertNumElements(ev, 1);
            ev = string(fullfile(ev(1).folder, ev(1).name));
            mev = dir(fullfile(d2, "cases", "in_m10", "*_evaluated.csv"));
            mev = string(fullfile(mev(1).folder, mev(1).name));
            clean = fullfile(testCase.work, "data", "rev1", "step1", "clean_gmf_rev1.csv");
            T = separation_by_distance_rev1([], ev, clean, tx_family="ATC", rx_family="NEXRAD", edges_km=[0:25:100 Inf], ...
                pct=100, ceiling_mhz=40, unsolvable_mhz=300, margin_eval=mev, margin_mhz=1);
            s = S(S.tx_family == "ATC" & S.rx_family == "NEXRAD", :);
            testCase.verifyEqual(s.rule_mhz, T.rule_mhz);
            testCase.verifyEqual(s.n_pairs, T.n_pairs);
            testCase.verifyLessThanOrEqual(max(s.max_mhz), 40);  % the ceiling
            % A second run with the same inputs skips the stage.
            out = evalc("retune_pipeline_rev1([], testCase.args{:});");
            testCase.verifyTrue(contains(out, "Step 2h_sep_distance: inputs unchanged, skipped"));
        end
    end
end
