classdef test_pipeline_margin_case_rev1 < matlab.unittest.TestCase
    %TEST_PIPELINE_MARGIN_CASE_REV1 A margin that only the scenarios sheet asks
    %   for still makes stage 2g compute the margin case (Nick, December 18,
    %   2026: "Fix the bug"). The cpsat_settings sheet has margin_mhz = 0 and
    %   the scenarios sheet has one scenario with margin_mhz = 1. The run
    %   stops after step 2; the scenarios stage may fail on the made-up
    %   laydown, so the test reads the stage files, not the result.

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
                "in_m10,20,99,-10,made up,screen"
                "in_m6,20,99,-6,made up,criterion"];
            scen = ["scenario,group,label,margin_mhz,margin_rank,source"
                "BASE,Baseline,made up,0,,made up"
                "BASE_MARGIN,Margin,made up,1,before_floor,made up"];
            f_ps = fullfile(in, "ps_m.csv"); f_ga = fullfile(in, "ga.csv");
            f_ca = fullfile(in, "cases.csv"); f_sc = fullfile(in, "scen.csv"); f_cp = fullfile(in, "cps.csv");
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

    methods
        function err = run_with(testCase, name, mhz, own, settings, rev)
            % The run with this scenarios sheet and these extra pipeline settings.
            a = testCase.args;
            x = a{find(cellfun(@(v) isequal(v, "inputs_xlsx"), a)) + 1};
            n = numel(name);
            S = table(name, repmat("g", n, 1), repmat("l", n, 1), mhz, own, repmat("s", n, 1), ...
                VariableNames=["scenario", "group", "label", "margin_mhz", "margin_case", "source"]);
            writetable(S, x, Sheet="scenarios", WriteMode="overwritesheet");
            P = readtable(x, setvartype(detectImportOptions(x, Sheet="pipeline_settings"), "string"));
            P = [P(:, ["setting", "value"]); array2table(settings, VariableNames=["setting", "value"])];
            writetable(P, x, Sheet="pipeline_settings", WriteMode="overwritesheet");
            a{find(cellfun(@(v) isequal(v, "rev"), a)) + 1} = rev; %#ok<NASGU> used inside the evalc text
            err = "";
            try
                evalc("retune_pipeline_rev1([], a{:});");
            catch e
                err = string(e.message);
            end
        end
    end

    methods (Test)
        function marginCaseRunsWhenOnlyAScenarioAsksForIt(testCase)
            a = testCase.args; %#ok<NASGU> used inside the evalc text
            why = "it didn't stop";
            try
                evalc("retune_pipeline_rev1([], a{:});");
            catch me
                % The scenarios stage may stop on the laydown; stage 2g comes first.
                why = string(me.identifier) + ": " + string(me.message);
            end
            rev = fullfile(testCase.work, "data", "rev1");
            testCase.verifyTrue(isfile(fullfile(rev, "stage_2g_cases.csv")), "stage 2g didn't run; the run stopped with " + why);
            testCase.verifyTrue(isfolder(fullfile(rev, "step2", "cases", "in_m10")), "no in_m10 case folder");
            testCase.verifyFalse(isfolder(fullfile(rev, "step2", "cases", "in_m6")), "a case no scenario asks for ran");
        end

        function badScenarioStopsBeforeStep1(testCase)
            err = testCase.run_with(["BASE"; "M"], ["0"; "-1"], [""; ""], strings(0, 2), 7);
            testCase.verifySubstring(err, "margin_mhz");
            testCase.verifyFalse(isfile(fullfile(testCase.work, "data", "rev7", "stage_1_clean_gmf.csv")));
        end

        function sepDistanceMarginGetsItsCase(testCase)
            % No scenario has a margin; stage 2h's margin pairs need in_m10.
            sep = ["sep_distance_pairs", "ATC>ATC"; "sep_distance_bin_km", "25"; "sep_distance_max_km", "100"; "sep_distance_pct", "100"
                "sep_distance_ceiling_mhz", "40"; "sep_distance_unsolvable_mhz", "300"; "sep_distance_margin_mhz", "1"];
            err = testCase.run_with("BASE", "0", "", sep, 8);
            testCase.verifyEqual(err, "");
            d = fullfile(testCase.work, "data", "rev8", "step2");
            testCase.verifyTrue(isfolder(fullfile(d, "cases", "in_m10")));
            testCase.verifyFalse(isfolder(fullfile(d, "cases", "in_m6")));
            testCase.verifyTrue(isfile(fullfile(d, "stage_2h_sep_distance.csv")) || isfile(fullfile(d, "..", "stage_2h_sep_distance.csv")));
        end

        function noMarginRunsNoCase(testCase)
            err = testCase.run_with("BASE", "0", "in_m6", strings(0, 2), 9);
            testCase.verifyEqual(err, "");
            testCase.verifyFalse(isfolder(fullfile(testCase.work, "data", "rev9", "step2", "cases")));
        end

        function aScenarioWithItsOwnMarginCaseGetsIt(testCase)
            % BASE_MARGIN takes the sheet's in_m10; OWN names in_m6. Both run.
            a = testCase.args; %#ok<NASGU> used inside the evalc text
            x = testCase.args{find(cellfun(@(v) isequal(v, "inputs_xlsx"), testCase.args)) + 1};
            S = table(["BASE"; "BASE_MARGIN"; "OWN"], repmat("Margin", 3, 1), repmat("made up", 3, 1), ["0"; "1"; "1"], [""; ""; "in_m6"], ...
                [""; "before_floor"; "last"], repmat("made up", 3, 1), ...
                VariableNames=["scenario", "group", "label", "margin_mhz", "margin_case", "margin_rank", "source"]);
            writetable(S, x, Sheet="scenarios", WriteMode="overwritesheet");
            evalc("retune_pipeline_rev1([], a{:});");
            rev = fullfile(testCase.work, "data", "rev1");
            testCase.verifyTrue(isfolder(fullfile(rev, "step2", "cases", "in_m10")), "no in_m10 case folder");
            testCase.verifyTrue(isfolder(fullfile(rev, "step2", "cases", "in_m6")), "no in_m6 case folder");
            R = readtable(fullfile(rev, "step3", "scenarios", "scenarios_summary.csv"), TextType="string", Delimiter=",");
            testCase.verifyEqual(sort(R.scenario), ["BASE"; "BASE_MARGIN"; "OWN"]);
        end
    end
end
