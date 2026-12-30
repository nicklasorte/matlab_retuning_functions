classdef test_retune_pipeline_settings_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_PIPELINE_SETTINGS_REV1 The pipeline settings sheet: every
    %   row required, numbers and lists parsed. Made-up values.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function rows = example()
            rows = [
                "separation_ceiling_mhz", "50"
                "optional_in_db", "-3"
                "optional_separation_mhz", "2"
                "sync_off_axis_lo_deg", "45"
                "sync_off_axis_hi_deg", "90"
                "step1_phase", "p1"
                "step2_phase", "p2"
                "unblock_phase", "p3"
                "max_blocker_rounds", "2"
                "blocker_radar_types", "T1;T2"
                "blocker_band_phases", "F1=p1;F2=p3"
                "whatif_bands_mhz", "300-310;290-310"
                "dropped_margin_db", "40"
                "gain_el_step_deg", "0.1"
                "gain_el_round_deg", "0.2"
                "gain_el_pad_deg", "0.3"
                "nexrad_pattern", "pat"
                "gain_models", "T1=nexrad;T2=k2"
                "sync_radar_types", "T2"
                "sync_variant", "sync"
                "sync_check_type", "T2"
                "sync_check_dbi", "NaN"
                "lb_in_kind", "kind text"
                "lb_notes", "note, with comma"];
        end

        function f = write(rows)
            f = string(tempname) + ".csv";
            T = table(rows(:, 1), rows(:, 2), VariableNames=["setting", "value"]);
            writetable(T, f);
        end
    end

    methods (Test)
        function parsesEveryRow(testCase)
            f = testCase.write(testCase.example());
            c = onCleanup(@() delete(f));
            s = retune_pipeline_settings_rev1([], f);
            testCase.verifyEqual(s.separation_ceiling_mhz, 50);
            testCase.verifyEqual(s.optional_in_db, -3);
            testCase.verifyEqual(s.sync_off_axis_deg, [45 90]);
            testCase.verifyEqual(s.blocker_radar_types, ["T1"; "T2"]);
            testCase.verifyEqual(s.blocker_families, ["F1"; "F2"]);
            testCase.verifyEqual(s.blocker_phases, ["p1"; "p3"]);
            testCase.verifyEqual(s.whatif_bands_mhz, {(300:310)'; (290:310)'});
            testCase.verifyEqual(s.gain_types, ["T1"; "T2"]);
            testCase.verifyEqual(s.gain_models, ["nexrad"; "k2"]);
            testCase.verifyEqual(s.sync_radar_types, "T2");
            testCase.verifyTrue(isnan(s.sync_check_dbi));
            testCase.verifyEqual(s.lb_notes, "note, with comma");
        end

        function infAndNanAreAllowed(testCase)
            rows = testCase.example();
            rows(rows(:, 1) == "separation_ceiling_mhz", 2) = "Inf";    % no ceiling
            rows(rows(:, 1) == "optional_in_db", 2) = "NaN";            % no optional pairs
            f = testCase.write(rows);
            c = onCleanup(@() delete(f));
            s = retune_pipeline_settings_rev1([], f);
            testCase.verifyEqual(s.separation_ceiling_mhz, Inf);
            testCase.verifyTrue(isnan(s.optional_in_db));
        end

        function replaceRadarTypes(testCase)
            % Optional: absent or "none" means no replacement; else from=to items.
            f = testCase.write(testCase.example());
            c = onCleanup(@() delete(f));
            s = retune_pipeline_settings_rev1([], f);
            testCase.verifyEqual(s.replace_from, strings(0, 1));
            testCase.verifyEqual(s.replace_to, strings(0, 1));
            rows = [testCase.example(); "replace_radar_types", "none"];
            f2 = testCase.write(rows);
            c2 = onCleanup(@() delete(f2));
            s = retune_pipeline_settings_rev1([], f2);
            testCase.verifyEmpty(s.replace_from);
            rows = [testCase.example(); "replace_radar_types", "T1=T3;T2=T3"];
            f3 = testCase.write(rows);
            c3 = onCleanup(@() delete(f3));
            s = retune_pipeline_settings_rev1([], f3);
            testCase.verifyEqual(s.replace_from, ["T1"; "T2"]);
            testCase.verifyEqual(s.replace_to, ["T3"; "T3"]);
            rows = [testCase.example(); "replace_radar_types", "T1"];       % no "="
            f4 = testCase.write(rows);
            c4 = onCleanup(@() delete(f4));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f4), "retune:pipelineSettings");
        end

        function peakGainNotForRadarsInStep(testCase)
            % The in-step gain step reads the plain gain table, so a radar
            % that rotates in step can't have a model with its own peak.
            rows = testCase.example();
            rows(rows(:, 1) == "gain_models", 2) = "T1=nexrad;T2=k2@31";
            rows(rows(:, 1) == "sync_radar_types", 2) = "T1";
            f = testCase.write(rows);
            c = onCleanup(@() delete(f));
            testCase.verifyEqual(retune_pipeline_settings_rev1([], f).gain_models, ["nexrad"; "k2@31"]);
            rows(rows(:, 1) == "sync_radar_types", 2) = "T2";
            f2 = testCase.write(rows);
            c2 = onCleanup(@() delete(f2));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f2), "retune:pipelineSettings");
        end

        function baselineRows(testCase)
            % Optional: absent or "none" turns step 2f off; bands need criteria.
            f = testCase.write(testCase.example());
            c = onCleanup(@() delete(f));
            s = retune_pipeline_settings_rev1([], f);
            testCase.verifyEqual(s.baseline_bands, "");
            rows = [testCase.example(); "baseline_bands_mhz", "300-310;310-320"; "baseline_criteria", "pair;-3"];
            f2 = testCase.write(rows);
            c2 = onCleanup(@() delete(f2));
            s = retune_pipeline_settings_rev1([], f2);
            testCase.verifyEqual(s.baseline_bands, "300-310;310-320");
            testCase.verifyEqual(s.baseline_criteria, "pair;-3");
            rows = [testCase.example(); "baseline_bands_mhz", "300-310"];
            f3 = testCase.write(rows);
            c3 = onCleanup(@() delete(f3));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f3), "retune:pipelineSettings");
        end

        function workbookRows(testCase)
            % Optional: absent or "none" is off; when on, three rows are required.
            f = testCase.write(testCase.example());
            c = onCleanup(@() delete(f));
            testCase.verifyEmpty(retune_pipeline_settings_rev1([], f).workbook_plans);
            rows = [testCase.example(); "workbook_plans", "Base plan=final;Other plan=S1"; "workbook_screen_in_db", "-3"
                "workbook_margin_mhz", "2"; "workbook_groups", "F1/A=First;F1/*=Second"];
            f2 = testCase.write(rows);
            c2 = onCleanup(@() delete(f2));
            s = retune_pipeline_settings_rev1([], f2);
            testCase.verifyEqual([s.workbook_sheets, s.workbook_plans], ["Base plan", "final"; "Other plan", "S1"]);
            testCase.verifyEqual([s.workbook_screen_in_db, s.workbook_margin_mhz], [-3 2]);
            testCase.verifyEqual(s.workbook_groups, ["F1/A", "First"; "F1/*", "Second"]);
            testCase.verifyEqual(s.workbook_page_header, "");
            for drop = ["workbook_screen_in_db", "workbook_margin_mhz", "workbook_groups"]
                f3 = testCase.write(rows(rows(:, 1) ~= drop, :));
                c3 = onCleanup(@() delete(f3));
                testCase.verifyError(@() retune_pipeline_settings_rev1([], f3), "retune:pipelineSettings");
                clear c3
            end
        end

        function stopAfterStep(testCase)
            % Optional: absent runs every step (3); 2 stops after step 2.
            f = testCase.write(testCase.example());
            c = onCleanup(@() delete(f));
            s = retune_pipeline_settings_rev1([], f);
            testCase.verifyEqual(s.stop_after_step, 3);
            f2 = testCase.write([testCase.example(); "stop_after_step", "2"]);
            c2 = onCleanup(@() delete(f2));
            s = retune_pipeline_settings_rev1([], f2);
            testCase.verifyEqual(s.stop_after_step, 2);
            f3 = testCase.write([testCase.example(); "stop_after_step", "1"]);    % only 2 or 3
            c3 = onCleanup(@() delete(f3));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f3), "retune:pipelineSettings");
        end

        function stepOneRules(testCase)
            % Optional rows (Nick, December 16, 2026): max_ant_height_m
            % (absent: Inf) and merge_half_mhz_pairs (absent: false).
            s = retune_pipeline_settings_rev1([], testCase.write(testCase.example()));
            testCase.verifyEqual(s.max_ant_height_m, Inf);
            testCase.verifyFalse(s.merge_half_mhz_pairs);
            s = retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "max_ant_height_m", "100"; "merge_half_mhz_pairs", "true"]));
            testCase.verifyEqual(s.max_ant_height_m, 100);
            testCase.verifyTrue(s.merge_half_mhz_pairs);
            for bad = {["max_ant_height_m", "tall"], ["max_ant_height_m", "0"], ["merge_half_mhz_pairs", "yes"]}
                testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write([testCase.example(); bad{1}])), ...
                    "retune:pipelineSettings", strjoin(bad{1}, "="));
            end
        end

        function runCasesSetting(testCase)
            % Optional row run_cases (Nick, December 17, 2026, 23:07):
            % all (absent: every case, as before), needed (the cases the
            % scenarios and the margin name), or none.
            s = retune_pipeline_settings_rev1([], testCase.write(testCase.example()));
            testCase.verifyEqual(s.run_cases, "all");
            for v = ["all" "needed" "none"]
                s = retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "run_cases", v]));
                testCase.verifyEqual(s.run_cases, v);
            end
            testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "run_cases", "some"])), ...
                "retune:pipelineSettings");
        end

        function channelPairSettings(testCase)
            % Optional rows (Nick, December 17, 2026, T1: merge each TPN-31
            % pair filed 1 MHz apart): merge_pair_mhz (absent: 0, off) and
            % merge_pair_types (";" list, needed when merge_pair_mhz > 0).
            s = retune_pipeline_settings_rev1([], testCase.write(testCase.example()));
            testCase.verifyEqual(s.merge_pair_mhz, 0);
            testCase.verifyEqual(s.merge_pair_types, string.empty(1, 0));
            s = retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "merge_pair_mhz", "1"; "merge_pair_types", "TPN-31; TPX"]));
            testCase.verifyEqual(s.merge_pair_mhz, 1);
            testCase.verifyEqual(s.merge_pair_types, ["TPN-31" "TPX"]);
            for bad = {["merge_pair_mhz", "-1"], ["merge_pair_mhz", "one"]}
                testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write([testCase.example(); bad{1}])), ...
                    "retune:pipelineSettings", strjoin(bad{1}, "="));
            end
            % A spacing with no types is an error.
            testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "merge_pair_mhz", "1"])), ...
                "retune:pipelineSettings");
        end

        function step3EngineSetting(testCase)
            % Optional row step3_engine: exact (absent) or cpsat.
            s = retune_pipeline_settings_rev1([], testCase.write(testCase.example()));
            testCase.verifyEqual(s.step3_engine, "exact");
            s = retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "step3_engine", "cpsat"]));
            testCase.verifyEqual(s.step3_engine, "cpsat");
            testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "step3_engine", "ga"])), ...
                "retune:pipelineSettings");
        end

        function nearAllAgenciesSetting(testCase)
            % Optional row near_all_agencies (absent: false); true or
            % false (Nick, December 18, 2026, 14:15: "Apply the 1 km rule
            % to all radars").
            s = retune_pipeline_settings_rev1([], testCase.write(testCase.example()));
            testCase.verifyFalse(s.near_all_agencies);
            s = retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "near_all_agencies", "true"]));
            testCase.verifyTrue(s.near_all_agencies);
            testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "near_all_agencies", "yes"])), ...
                "retune:pipelineSettings");
        end

        function sepDistanceSettings(testCase)
            % Optional sep_distance_pairs (absent or none: off); when on, the
            % bin, max, pct, ceiling and unsolvable rows are required;
            % sep_distance_margin_mhz is optional (absent: 0).
            s = retune_pipeline_settings_rev1([], testCase.write(testCase.example()));
            testCase.verifyEmpty(s.sep_distance_tx);
            on = [testCase.example(); "sep_distance_pairs", "A>B; B>B"; "sep_distance_bin_km", "25"; "sep_distance_max_km", "400"
                "sep_distance_pct", "100"; "sep_distance_ceiling_mhz", "Inf"; "sep_distance_unsolvable_mhz", "300"];
            s = retune_pipeline_settings_rev1([], testCase.write(on));
            testCase.verifyEqual(s.sep_distance_tx, ["A"; "B"]);
            testCase.verifyEqual(s.sep_distance_rx, ["B"; "B"]);
            testCase.verifyEqual([s.sep_distance_bin_km, s.sep_distance_max_km, s.sep_distance_pct, s.sep_distance_ceiling_mhz, ...
                s.sep_distance_unsolvable_mhz, s.sep_distance_margin_mhz], [25 400 100 Inf 300 0]);
            s = retune_pipeline_settings_rev1([], testCase.write([on; "sep_distance_margin_mhz", "1"]));
            testCase.verifyEqual(s.sep_distance_margin_mhz, 1);
            bad = {on(1:end-1, :), ...                                        % unsolvable row missing
                [testCase.example(); "sep_distance_pairs", "A-B"; on(end-4:end, :)], ...   % no ">"
                [on; "sep_distance_margin_mhz", "-1"]};
            bad{end+1} = on; bad{end}(end-3, 2) = "410";                       % max not a multiple of the bin
            for k = 1:numel(bad)
                testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write(bad{k})), "retune:pipelineSettings", ...
                    sprintf("bad case %d", k));
            end
        end

        function nearAgencySetting(testCase)
            % Optional row near_agency_km (absent: 0, no check); a number
            % at least 0 (red team RT-07, December 16, 2026).
            s = retune_pipeline_settings_rev1([], testCase.write(testCase.example()));
            testCase.verifyEqual(s.near_agency_km, 0);
            s = retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "near_agency_km", "1"]));
            testCase.verifyEqual(s.near_agency_km, 1);
            for bad = ["close", "-1"]
                testCase.verifyError(@() retune_pipeline_settings_rev1([], testCase.write([testCase.example(); "near_agency_km", bad])), ...
                    "retune:pipelineSettings", bad);
            end
        end

        function missingRowFails(testCase)
            rows = testCase.example();
            f = testCase.write(rows(2:end, :));
            c = onCleanup(@() delete(f));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f), "retune:pipelineSettings");
        end

        function textWhereNumberFails(testCase)
            rows = testCase.example();
            rows(rows(:, 1) == "dropped_margin_db", 2) = "forty";
            f = testCase.write(rows);
            c = onCleanup(@() delete(f));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f), "retune:pipelineSettings");
        end

        function badListFails(testCase)
            rows = testCase.example();
            rows(rows(:, 1) == "whatif_bands_mhz", 2) = "300;290-310";     % a band without a range
            f = testCase.write(rows);
            c = onCleanup(@() delete(f));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f), "retune:pipelineSettings");
            rows = testCase.example();
            rows(rows(:, 1) == "gain_models", 2) = "T1=nexrad;T2";          % a type without a model
            f2 = testCase.write(rows);
            c2 = onCleanup(@() delete(f2));
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f2), "retune:pipelineSettings");
        end
    end
end
