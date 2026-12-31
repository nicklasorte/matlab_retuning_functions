classdef test_pipeline_workbook_rev1 < matlab.unittest.TestCase
    %TEST_PIPELINE_WORKBOOK_REV1 With the workbook_* settings the pipeline
    %   writes the link budget and frequency workbook after the final plan
    %   (step 4), and stops before step 1 when a setting can't work.
    %   A run on some states lists only their records, and a scenario's plan
    %   can be a sheet. Made-up laydown. The rows are checked by the function itself against
    %   the separations the plan was solved with.

    properties
        work
        args
        plans = "Final plan=final;Scenario=OTHER"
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
                "stop_after_step", "3"; "step3_engine", "cpsat"; "run_cases", "none"; "run_scenarios", "true"
                "workbook_plans", testCase.plans; "workbook_screen_in_db", "0"; "workbook_margin_mhz", "1"
                "workbook_groups", "ATC/*=Airport;NEXRAD/*=Weather"; "workbook_page_header", "MADE UP"];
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
                "margin_mhz", "0"; "margin_case", "in_m10"; "separation", "calculated"; "calculated_ceiling_mhz", "40"
                "gmf_cap", "radar"; "gmf_cap_from_mhz", "40"];
            cases = ["case_id,itm_reliability_pct,mac_pct_nexrad_end,in_db,source,purpose"
                "base,20,99,,made up,criterion"
                "in_m10,20,99,-10,made up,screen"];
            scen = ["scenario,group,label,seconds,source"
                "OTHER,Made up,made up,15,made up"];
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
        function writes_the_workbook(testCase)
            retune_pipeline_rev1([], testCase.args{:});
            rd = fullfile(testCase.work, "data", "rev1");
            x = dir(fullfile(rd, "workbook", "*.xlsx"));
            testCase.assertNumElements(x, 1);
            x = string(fullfile(x.folder, x.name));
            testCase.verifyEqual(sheetnames(x), ["Link budget"; "Final plan"; "Scenario"]);
            % The summary doesn't wait for the workbook.
            testCase.verifyTrue(isfile(fullfile(rd, "pipeline_summary.txt")));
            testCase.verifyTrue(any(startsWith(readlines(fullfile(rd, "pipeline_summary.txt")), "plans in the workbook: ")));
            testCase.verifyTrue(isfile(fullfile(rd, "stage_4_workbook.csv")));
            L = readtable(x, Sheet="Link budget", TextType="string", VariableNamingRule="preserve");
            testCase.verifyGreaterThan(height(L), 0);
            testCase.verifyGreaterThan(min(L.("I/N on one channel (dB)")), 0);
            G = readtable(fullfile(rd, "step1", "clean_gmf_rev1.csv"), TextType="string", Delimiter=",");
            P = readtable(x, Sheet="Final plan", TextType="string", VariableNamingRule="preserve");
            testCase.verifyEqual(height(P), height(G));
            % The sheet's frequencies are the plan file's.
            run = strtrim(readlines(fullfile(rd, "final_plan_run.txt"), EmptyLineRule="skip"));
            F = readtable(fullfile(rd, "step3", run, "plan_" + run + ".csv"), TextType="string", Delimiter=",");
            [ok, k] = ismember(F.radar_id, P.("GMF serial"));
            testCase.assertTrue(all(ok));
            on = F.released == 0;
            testCase.verifyEqual(P.("New frequency (MHz)")(k(on)), F.new_freq_mhz(on));
            out = evalc("retune_pipeline_rev1([], testCase.args{:});");
            testCase.verifyTrue(contains(out, "Step 4_workbook: inputs unchanged, skipped"));
            % A changed plan file reruns the step; a moved rev folder still
            % finds the scenario's plan beside its summary.
            sf = fullfile(rd, "step3", "scenarios", "scenarios_summary.csv");
            S = readlines(sf);
            testCase.assertTrue(any(contains(S, extractBefore(rd, strlength(rd) - 3))));
            S = replace(S, extractBefore(rd, strlength(rd) - 3), "/no/such/place/");
            writelines(S, sf);
            pf = fullfile(rd, "step3", run, "plan_" + run + ".csv");
            old = dir(x);
            pause(1.1);
            F.switch_wave(1) = F.switch_wave(1) + 1;
            writetable(F, pf);
            txt = evalc("retune_pipeline_rev1([], testCase.args{:});");
            testCase.verifyTrue(contains(txt, "Step 4_workbook: running"));
            now_ = dir(x);
            testCase.verifyGreaterThan(now_.datenum, old.datenum);
        end

        function the_band_edges_and_a_listed_pair_reach_every_step(testCase)
            % The rule in the CP-SAT sheet, and the ATC radars A (2705 and
            % 2715 MHz) and B (2750 and 2760 MHz) as a listed pair: 35 MHz
            % apart today, 40 MHz (the ceiling) without the list, since
            % gmf_cap is record here. The plan, the scenario, and the
            % workbook (which checks itself against both plans) agree.
            a = testCase.args;
            rd = fullfile(testCase.work, "data", "rev1");
            x = a{find(cellfun(@(v) isequal(v, "inputs_xlsx"), a)) + 1};
            C = readtable(x, Sheet="cpsat_settings", TextType="string");
            C.value(C.setting == "gmf_cap") = "record";
            C.value(C.setting == "gmf_cap_from_mhz") = "none";
            C = [C; table(["atc_emission_band_mhz"; "atc_edge_att_db"; "todays_separation_pairs"], ...
                ["2801-2900"; "3"; "FAA 000102|FAA 000103"], VariableNames=["setting", "value"])];
            writetable(C, x, Sheet="cpsat_settings", WriteMode="overwritesheet");
            retune_pipeline_rev1([], a{:});
            run = strtrim(readlines(fullfile(rd, "final_plan_run.txt"), EmptyLineRule="skip"));
            V = readtable(fullfile(rd, "step3", run, "atc_edges_" + run + ".csv"), TextType="string", Delimiter=",");
            testCase.verifyTrue(all(V.inside == 1));
            F = readtable(fullfile(rd, "step3", run, "edges_" + run + ".csv"), TextType="string", Delimiter=",");
            r = ismember(F.tx, ["FAA 000101", "FAA 000102"]) & ismember(F.rx, ["FAA 000103", "FAA 000104"]);
            testCase.verifyEqual(unique(F.required_mhz(r)), 35);
            testCase.verifyEqual(unique(F.required_lb_mhz(r)), 40);
            S = readtable(fullfile(rd, "step3", "scenarios", "scenarios_summary.csv"), TextType="string", Delimiter=",");
            testCase.verifyEqual(S.atc_outside_band, 0);
            w = dir(fullfile(rd, "workbook", "*.xlsx"));
            W = readtable(fullfile(w.folder, w.name), Sheet="Link budget", TextType="string", VariableNamingRule="preserve");
            testCase.verifyTrue(any(W.("Hybrid set by") == "Today's separation (listed pair)"));
        end

        function a_bad_setting_stops_before_step_1(testCase)
            a = testCase.args;
            k = find(cellfun(@(v) isequal(v, "states"), a));
            testCase.assertNotEmpty(k);
            x = a{find(cellfun(@(v) isequal(v, "inputs_xlsx"), a)) + 1};
            P = readtable(x, Sheet="pipeline_settings", TextType="string");
            P.value(P.setting == "workbook_plans") = "Final plan=NOT_THERE";
            writetable(P, x, Sheet="pipeline_settings", WriteMode="overwritesheet");
            testCase.verifyError(@() retune_pipeline_rev1([], a{:}), "retune:inputsWorkbook");
            testCase.verifyFalse(isfile(fullfile(testCase.work, "data", "rev1", "step1", "clean_gmf_rev1.csv")));
        end

        function display_settings_keep_the_plan(testCase)
            % A new header reruns step 4 only. Turning the workbook off, or on
            % for a finished run, doesn't solve again either. A family with no
            % group stops the run after step 1, before path loss.
            a = testCase.args;
            retune_pipeline_rev1([], a{:});
            rd = fullfile(testCase.work, "data", "rev1");
            before = readlines(fullfile(rd, "final_plan_run.txt"));
            x = a{find(cellfun(@(v) isequal(v, "inputs_xlsx"), a)) + 1};
            P = readtable(x, Sheet="pipeline_settings", TextType="string");
            Q = P;
            Q.value(Q.setting == "workbook_page_header") = "OTHER";
            writetable(Q, x, Sheet="pipeline_settings", WriteMode="overwritesheet");
            txt = evalc("retune_pipeline_rev1([], a{:});");
            testCase.verifySubstring(txt, "Step 3_plans: inputs unchanged, skipped");
            testCase.verifySubstring(txt, "Step 4_workbook: running");
            writetable(P(~startsWith(P.setting, "workbook_"), :), x, Sheet="pipeline_settings", WriteMode="overwritesheet");
            txt = evalc("retune_pipeline_rev1([], a{:});");
            testCase.verifySubstring(txt, "Step 3_plans: inputs unchanged, skipped");
            testCase.verifyEqual(readlines(fullfile(rd, "final_plan_run.txt")), before);
            % The filtered copy loses only the workbook rows, and a real setting
            % still solves again.
            T3 = readtable(fullfile(rd, "inputs", "pipeline_settings_step3_rev1.csv"), TextType="string", Delimiter=",");
            testCase.verifyEqual(sort(string(T3.setting)), sort(P.setting(~startsWith(P.setting, "workbook_"))));
            Q = P;
            Q.value(Q.setting == "max_blocker_rounds") = "2";
            writetable(Q, x, Sheet="pipeline_settings", WriteMode="overwritesheet");
            txt = evalc("retune_pipeline_rev1([], a{:});");
            testCase.verifySubstring(txt, "Step 3: CP-SAT plan");
            Q = P;
            Q.value(Q.setting == "workbook_groups") = "ATC/*=Airport";
            writetable(Q, x, Sheet="pipeline_settings", WriteMode="overwritesheet");
            b = a; b{find(cellfun(@(v) isequal(v, "rev"), a)) + 1} = 2;
            testCase.verifyError(@() retune_pipeline_rev1([], b{:}), "retune:workbook");
            rd2 = fullfile(testCase.work, "data", "rev2");
            testCase.verifyTrue(isfile(fullfile(rd2, "step1", "clean_gmf_rev2.csv")));
            testCase.verifyEmpty(dir(fullfile(rd2, "step2", "*.csv")));
        end

        function some_states_only(testCase)
            G = testCase.args;
            % WXTOWN goes to another state, outside this run: the weather radar
            % then needs no group. The four TESTVILLE records stay.
            xi = G{find(cellfun(@(v) isequal(v, "inputs_xlsx"), G)) + 1};
            Q = readtable(xi, Sheet="pipeline_settings", TextType="string");
            Q.value(Q.setting == "workbook_groups") = "ATC/*=Airport";
            writetable(Q, xi, Sheet="pipeline_settings", WriteMode="overwritesheet");
            x = G{find(cellfun(@(v) isequal(v, "gmf_xlsx"), G)) + 1};
            R = readtable(x, TextType="string");
            R.XSC(R.XAL == "WXTOWN") = "MD";
            writetable(R, x, WriteMode="overwritesheet");
            G{find(cellfun(@(v) isequal(v, "states"), G)) + 1} = "VA";
            retune_pipeline_rev1([], G{:});
            x = dir(fullfile(testCase.work, "data", "rev1", "workbook", "*.xlsx"));
            P = readtable(fullfile(x.folder, x.name), Sheet="Final plan", TextType="string", VariableNamingRule="preserve");
            testCase.verifyEqual(unique(P.State), "VA");
            testCase.verifyEqual(height(P), 4);
        end
    end
end
