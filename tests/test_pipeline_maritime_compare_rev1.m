classdef test_pipeline_maritime_compare_rev1 < matlab.unittest.TestCase
    %TEST_PIPELINE_MARITIME_COMPARE_REV1 With a channel_limits sheet, the
    %   pipeline compares the limits with today's GMF frequencies right after
    %   step 1 (retune_maritime_compare_rev1) and writes
    %   step1/maritime_compare_rev1.csv. The made-up laydown's limits sheet
    %   has no rows, so every NEXRAD record is "no limit". The run stops
    %   after step 2; the test reads the step 1 files, not the result.

    properties
        work
        args
        args_xlsx       % limits in a separate Excel file (limits_xlsx), no sheet in the inputs workbook
        args_both       % a channel_limits sheet and a limits_xlsx at once
    end

    methods (TestClassSetup)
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
                "stop_after_step", "2"; "step3_engine", "cpsat"; "run_scenarios", "true"; "run_cases", "needed"];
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
            pack_csvs_to_workbook_rev1([], [cfg; f_ga; f_ps; L.exclusion_csv; L.shared_csv; f_cp; f_ca; f_sc; f_li], ...
                ["radar_systems"; "tx_emission_masks"; "rx_selectivity"; "pair_inputs"; "run_settings"; ...
                "gmf_equipment_map"; "ga_settings"; "pipeline_settings"; "gmf_exclusions"; "gmf_shared_locations"; ...
                "cpsat_settings"; "link_budget_cases"; "scenarios"; "channel_limits"], x);
            testCase.args = {"gmf_xlsx", L.gmf_xlsx, "inputs_xlsx", x, "rev", 1, "states", "all", ...
                "work_root", testCase.work, "deps_csv", d, "use_pool", false, "code_folder", ext, ...
                "cache_dir", fullfile(testCase.work, "cache")};
            % The same inputs without the channel_limits sheet, and the limits
            % as their own Excel file (sheet channel_limits), as the maritime
            % NEXRAD run writes them (Nick, December 19, 2026).
            x2 = fullfile(in, "inputs_nolimits.xlsx");
            pack_csvs_to_workbook_rev1([], [cfg; f_ga; f_ps; L.exclusion_csv; L.shared_csv; f_cp; f_ca; f_sc], ...
                ["radar_systems"; "tx_emission_masks"; "rx_selectivity"; "pair_inputs"; "run_settings"; ...
                "gmf_equipment_map"; "ga_settings"; "pipeline_settings"; "gmf_exclusions"; "gmf_shared_locations"; ...
                "cpsat_settings"; "link_budget_cases"; "scenarios"], x2);
            lx = fullfile(in, "maritime_limits.xlsx");
            pack_csvs_to_workbook_rev1([], f_li, "channel_limits", lx);
            a2 = testCase.args; a2{4} = x2;
            testCase.args_xlsx = [a2, {"limits_xlsx", lx, "rev", 2}];
            testCase.args_both = [testCase.args, {"limits_xlsx", lx, "rev", 3}];
        end
    end

    methods (Test)
        function compareWrittenAfterStep1(testCase)
            a = testCase.args; %#ok<NASGU> used inside the evalc text
            try
                evalc("retune_pipeline_rev1([], a{:});");
            catch
                % Later stages may stop on the laydown; the comparison comes right after step 1.
            end
            d1 = fullfile(testCase.work, "data", "rev1", "step1");
            f = fullfile(d1, "maritime_compare_rev1.csv");
            testCase.assertTrue(isfile(f), "no maritime_compare_rev1.csv after step 1");
            testCase.verifyTrue(isfile(fullfile(d1, "maritime_compare_rev1_summary.csv")));
            C = readtable(f, TextType="string", Delimiter=",");
            G = readtable(fullfile(d1, "clean_gmf_rev1.csv"), TextType="string", Delimiter=",");
            % One row per NEXRAD record of the clean records, all "no limit".
            testCase.verifyEqual(height(C), nnz(G.family == "NEXRAD"));
            testCase.verifyGreaterThan(height(C), 0);
            testCase.verifyEqual(unique(C.status), "no limit");
        end

        function limitsFromSeparateExcelFile(testCase)
            % limits_xlsx: the comparison still runs after step 1 (rev2).
            a = testCase.args_xlsx; %#ok<NASGU> used inside the evalc text
            try
                evalc("retune_pipeline_rev1([], a{:});");
            catch
            end
            d1 = fullfile(testCase.work, "data", "rev2", "step1");
            testCase.verifyTrue(isfile(fullfile(d1, "maritime_compare_rev2.csv")), "no comparison with limits_xlsx");
            testCase.verifyTrue(isfile(fullfile(testCase.work, "data", "rev2", "inputs", "channel_limits_rev1.csv")), ...
                "the limits weren't unpacked into the rev's inputs");
        end

        function limitsInTwoPlacesStop(testCase)
            % A channel_limits sheet and a limits_xlsx at once is ambiguous: stop.
            a = testCase.args_both;
            testCase.verifyError(@() retune_pipeline_rev1([], a{:}), "retune:inputsWorkbook");
        end
    end
end
