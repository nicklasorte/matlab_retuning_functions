classdef test_cpsat_nc_baseline_rev1 < matlab.unittest.TestCase
    %TEST_CPSAT_NC_BASELINE_REV1 Step 3 baseline "nexrad_clear_single_move":
    %   stage A (every NEXRAD clear of the ATC band, guard band profile)
    %   sets the ATC frequencies; stage B moves each NEXRAD once, down
    %   toward a floor, NEXRAD first. Made-up records and bands:
    %     A1  ATC    site 1  2710 MHz  } one radar (A2 retires)
    %     A2  ATC    site 1  2750 MHz  }
    %     B1  ATC    site 2  2850 MHz
    %     N1  NEXRAD site 3  2760 MHz
    %     N2  NEXRAD site 4  2850 MHz
    %     N3  NEXRAD site 5  2910 MHz  (fixed today; has an ATC row)
    %   Rows: A1-N1 30, A1-B1 20, B1-N3 40 MHz (both directions).

    properties
        gmf
        lb
        ga
        c
        tmp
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
            testCase.tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            s = ["n1_move_family", "NEXRAD"; "n1_from_lo_mhz", "2700"; "n1_from_hi_mhz", "2800"; "n1_to_lo_mhz", "2800"; "n1_to_hi_mhz", "3000"
                "n2_move_family", "ATC"; "n2_from_lo_mhz", "2700"; "n2_from_hi_mhz", "2800"; "n2_to_lo_mhz", "2800"; "n2_to_hi_mhz", "2900"
                "n2_after", "n1"; "n1_search_order", "high_first"; "n2_search_order", "high_first"; "n1_optional_from_hi_mhz", "2800"
                "n2_optional_from_hi_mhz", "2800"; "n1_avoid_below_mhz", "2800"; "n2_avoid_below_mhz", "2810"; "raster_mhz", "1"
                "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"; "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
            testCase.ga = table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]);
            testCase.gmf = table(["A1"; "A2"; "B1"; "N1"; "N2"; "N3"], ["ATC"; "ATC"; "ATC"; "NEXRAD"; "NEXRAD"; "NEXRAD"], ...
                ["ASR-9"; "ASR-9"; "ASR-9"; "WSR-88D"; "WSR-88D"; "WSR-88D"], [1; 1; 2; 3; 4; 5], ["L1"; "L1"; "L2"; "L3"; "L4"; "L5"], ...
                [2710; 2750; 2850; 2760; 2850; 2910], repmat("XX", 6, 1), ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            testCase.lb = table(["A1"; "N1"; "A1"; "B1"; "B1"; "N3"], ["N1"; "A1"; "B1"; "A1"; "N3"; "B1"], [30; 30; 20; 20; 40; 40], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            v = ["atc_family", "ATC"; "nexrad_family", "NEXRAD"; "single_freq_atc", "true"; "keep_rule", "lowest_in_band"
                "keep_band_mhz", "2700-2800"; "release_first", "true"; "move_all_atc", "false"; "add_nexrad_band_mhz", "2800-2900"
                "core_band_mhz", "2700-2800"; "waterfall", "true"; "waterfall_band_mhz", "2700-2900"; "atc_band_mhz", "2800-2900"
                "nexrad_band_mhz", "2800-3000"; "avoid_below_mhz", "2810"; "bonus_at_mhz", "2900"; "w_core", "1000000"
                "w_bonus", "1000"; "w_below", "1"; "hybrid", "false"; "w_core_hybrid", "1000000000"; "w_keep_hybrid", "200000"
                "step_order", "none"; "must_move_optional", "false"; "goal2", "guard_nex_top"; "nexrad_soft_top_mhz", "3000"
                "w2_atc_guard", "1000000000"; "w2_nexrad_above", "100000"; "w2_nexrad_mhz_above", "1"; "mode", "ordered"
                "seconds", "20"; "workers", "1"; "max_rounds", "50"
                "baseline", "nexrad_clear_single_move"; "nc_clear_ref_mhz", "2900"; "nc_nexrad_band_mhz", "2800-3100"
                "nc_nexrad_soft_top_mhz", "3020"; "nc_guard_thresholds_mhz", "2810;2820;2830"
                "nc_floor_mhz", "2900"; "nc_keep_at_or_below_mhz", "3000"; "nc_stage_b_mode", "phased"];
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            writetable(table(v(:, 1), v(:, 2), VariableNames=["setting", "value"]), f);
            testCase.c = read_cpsat_settings_rev1([], f);
        end
    end

    methods (Test)
        function settingsReadTheBaseline(testCase)
            % By hand: thresholds [2810 2820 2830], band [2800 3100].
            testCase.verifyEqual(testCase.c.baseline, "nexrad_clear_single_move");
            testCase.verifyEqual(testCase.c.nc_guard_thresholds_mhz, [2810 2820 2830]);
            testCase.verifyEqual(testCase.c.nc_nexrad_band_mhz, [2800 3100]);
            testCase.verifyEqual(testCase.c.nc_stage_b_mode, "phased");
        end

        function oldSettingsRunAsBefore(testCase)
            % A file with no baseline row reads as "standard".
            T = read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            T = T(~startsWith(T.setting, ["baseline", "nc_"]), :);
            f = fullfile(testCase.tmp, "old.csv"); writetable(T, f);
            testCase.verifyEqual(read_cpsat_settings_rev1([], f).baseline, "standard");
        end

        function baselineNeedsItsSettings(testCase)
            T = read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            T = T(T.setting ~= "nc_floor_mhz", :);
            f = fullfile(testCase.tmp, "bad.csv"); writetable(T, f);
            % the message names the missing setting, so the error is for it
            try
                read_cpsat_settings_rev1([], f);
                testCase.verifyFail("no error");
            catch e
                testCase.verifyEqual(string(e.identifier), "retune:cpsatSettings");
                testCase.verifySubstring(e.message, "nc_floor_mhz");
            end
        end

        function stageARecords(testCase)
            % By hand: records A1 B1 N1 N2 N3 (A2 retired). r_max: N1 30
            % (A1), N2 0, N3 40 (B1). N3 (fixed at 2910) becomes a step-1
            % mover with no bonus. NEXRAD movers' band 2800-3100. Level 3:
            % N1 below 2930, N3 below 2940 (count weight, then 1 per MHz
            % short). Levels 4-6: ATC movers below 2810, 2820, 2830. Level
            % 7: NEXRAD over 3020. Second-goal weights cleared.
            [P, E] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, testCase.c);
            [Ra, ma] = cpsat_nc_stage_a_rev1([], R, P, E, m, testCase.c);
            testCase.verifyEqual(Ra.record_id, ["A1"; "B1"; "N1"; "N2"; "N3"]);
            n3 = Ra.record_id == "N3";
            testCase.verifyEqual(Ra.step(n3), 1);
            testCase.verifyEqual(Ra.w_bonus(n3), 0);
            testCase.verifyTrue(ma.mv(n3));
            nx = Ra.record_id == ["N1" "N2" "N3"];
            testCase.verifyEqual(Ra.cand_hi_mhz(any(nx, 2)), [3100; 3100; 3100]);
            testCase.verifyEqual(Ra.L3_below_mhz(any(nx, 2)), ["2930"; ""; "2940"]);
            testCase.verifyEqual(Ra.L3_short_mhz(any(nx, 2)), ["2930"; ""; "2940"]);
            testCase.verifyEqual(Ra.L4_below_mhz, ["2810"; "2810"; ""; ""; ""]);
            testCase.verifyEqual(Ra.L6_below_mhz, ["2830"; "2830"; ""; ""; ""]);
            testCase.verifyEqual(Ra.L7_over_mhz, [""; ""; "3020"; "3020"; "3020"]);
            testCase.verifyEqual(Ra.w2_below, zeros(5, 1));
            % count weight beats every MHz short: 3 NEXRAD movers x 300 MHz + 1
            testCase.verifyEqual(str2double(Ra.L3_w_below(Ra.record_id == "N1")), 901);
        end

        function stageBRecords(testCase)
            % Stage A plan (made up): A1 to 2900, B1 to 2880, N1 3000, N2
            % 2990, N3 3020. By hand: A1 cand 2900-2900 must move, B1
            % 2880-2880 must move; NEXRAD 2900-3100, steps NEXRAD 1, ATC 2;
            % level 3 below 3001 weight -1; level 4 over 2900 weight 1.
            [P, E] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, testCase.c);
            [Ra, ma] = cpsat_nc_stage_a_rev1([], R, P, E, m, testCase.c);
            pa = table(Ra.record_id, [1; 1; 1; 1; 1], [2900; 2880; 3000; 2990; 3020], [2; 1; 3; 4; 5], zeros(5, 1), ...
                VariableNames=["record_id", "moved", "new_freq_mhz", "switch_seq", "released"]);
            Rb = cpsat_nc_stage_b_rev1([], Ra, pa, ma, testCase.c);
            testCase.verifyEqual([Rb.cand_lo_mhz(1:2) Rb.cand_hi_mhz(1:2)], [2900 2900; 2880 2880]);
            testCase.verifyEqual(Rb.must_move(1:2), [1; 1]);
            testCase.verifyEqual(Rb.step, [2; 2; 1; 1; 1]);
            testCase.verifyEqual([Rb.cand_lo_mhz(3:5) Rb.cand_hi_mhz(3:5)], repmat([2900 3100], 3, 1));
            testCase.verifyEqual(Rb.L3_below_mhz(3:5), repmat("3001", 3, 1));
            testCase.verifyEqual(Rb.L3_w_below(3:5), repmat("-1", 3, 1));
            testCase.verifyEqual(Rb.L4_over_mhz(3:5), repmat("2900", 3, 1));
            testCase.verifyFalse(any(startsWith(string(Rb.Properties.VariableNames), "L5_")));
        end

        function endToEnd(testCase)
            % Both stages with CP-SAT. By hand: A1 and N1 (core) clear; the
            % plan passes the check; ATC end where stage A put them; N1 ends
            % at least 30 MHz above A1 and at or below 3000 MHz; every
            % NEXRAD at or above 2900; N1 and N3 move once (one new frequency).
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=fullfile(d, "cpsat_settings_rev1.csv"), ...
                step1_phase="n1", step2_phase="n2", out_root=d);
            [~, run_id] = fileparts(run_dir);
            plan = readtable(fullfile(run_dir, "plan_" + run_id + ".csv"), TextType="string");
            pa = readtable(fullfile(run_dir, "plan_" + run_id + "_stage_a.csv"), TextType="string");
            testCase.verifyEqual(nnz(plan.core == 1 & (plan.new_freq_mhz ~= plan.current_freq_mhz)), 2);
            a = plan.family == "ATC";
            testCase.verifyEqual(plan.new_freq_mhz(a), pa.new_freq_mhz(a));
            n1 = plan.radar_id == "N1"; a1 = plan.radar_id == "A1";
            testCase.verifyGreaterThanOrEqual(plan.new_freq_mhz(n1) - plan.new_freq_mhz(a1), 30);
            testCase.verifyLessThanOrEqual(plan.new_freq_mhz(n1), 3000);
            testCase.verifyTrue(all(plan.new_freq_mhz(plan.family == "NEXRAD") >= 2900));
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "baseline: nexrad_clear_single_move")));
            testCase.verifyTrue(any(contains(txt, "failing 0")));
            testCase.verifyTrue(any(contains(txt, "core cleared: 2 of 2")));
        end

        function channelLimitsEndToEnd(testCase)
            % Maritime limits through both stages (channel_limits on,
            % limits_floor_mhz 2800). N1 may not end in 2940-3100 and N3,
            % on 2910 today, may not stay in 2900-2915. By hand: N1 ends in
            % 2900-2939 (stage B floor 2900, below the hole), N3 moves and
            % ends outside 2900-2915, no record ends on a forbidden
            % channel (the violations file is empty), and the plan check
            % still passes.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            T = read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            T = [T; table(["channel_limits"; "limits_floor_mhz"], ["on"; "2800"], VariableNames=["setting", "value"])];
            writetable(T, fullfile(d, "cpsat_settings_rev1.csv"));
            L = table(["N1"; "N3"], [2940; 2900], [3100; 2915], VariableNames=["record_id", "forbid_lo_mhz", "forbid_hi_mhz"]);
            writetable(L, fullfile(d, "limits.csv"));
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=fullfile(d, "cpsat_settings_rev1.csv"), ...
                step1_phase="n1", step2_phase="n2", out_root=d, limits_file=fullfile(d, "limits.csv"));
            [~, run_id] = fileparts(run_dir);
            plan = readtable(fullfile(run_dir, "plan_" + run_id + ".csv"), TextType="string");
            fin = plan.current_freq_mhz; mvd = plan.new_freq_mhz ~= plan.current_freq_mhz; fin(mvd) = plan.new_freq_mhz(mvd);
            n1 = plan.radar_id == "N1"; n3 = plan.radar_id == "N3";
            testCase.verifyGreaterThanOrEqual(fin(n1), 2900);
            testCase.verifyLessThanOrEqual(fin(n1), 2939);
            testCase.verifyTrue(fin(n3) < 2900 || fin(n3) > 2915);
            V = readtable(fullfile(run_dir, "limit_violations_" + run_id + ".csv"), TextType="string");
            testCase.verifyEqual(height(V), 0);
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "failing 0")));
        end

        function channelLimitsNoChannelStops(testCase)
            % A hole over 2700-3100 leaves N1 no channel even at the floor:
            % the run stops with retune:limits before any solve.
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            T = read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            T = [T; table(["channel_limits"; "limits_floor_mhz"], ["on"; "2800"], VariableNames=["setting", "value"])];
            writetable(T, fullfile(d, "cpsat_settings_rev1.csv"));
            writetable(table("N1", 2700, 3100, VariableNames=["record_id", "forbid_lo_mhz", "forbid_hi_mhz"]), fullfile(d, "limits.csv"));
            testCase.verifyError(@() retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=fullfile(d, "cpsat_settings_rev1.csv"), ...
                step1_phase="n1", step2_phase="n2", out_root=d, limits_file=fullfile(d, "limits.csv")), "retune:limits");
        end

        function hybridStageBFixesKeepWeightOnStayers(testCase)
            % Two-frequency run (hybrid, Nick, December 18, 2026). B2 is a
            % second frequency of radar B1 (site 2, 2870 MHz). By hand: in
            % stage A B2 is optional (w_keep above 0); the stage A plan keeps
            % it where it is (moved 0, released 0), so stage B fixes it
            % (step 0) and its keep weight must be 0, or the solver rejects
            % an optional record that can't move. A1 moves to 2900 and
            % keeps step 2 and its keep weight of 0.
            [c2, gmf2] = testCase.two_freq_inputs();
            [P, E] = cpsat_problem_rev1([], gmf2, testCase.lb, testCase.ga, c2, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, c2);
            [Ra, ma] = cpsat_nc_stage_a_rev1([], R, P, E, m, c2);
            ib2 = find(Ra.record_id == "B2");
            testCase.verifyGreaterThan(Ra.w_keep(ib2), 0);
            moved = double(ismember(Ra.record_id, ["A1" "N1" "N2" "N3"]));
            newf = Ra.current_freq_mhz; newf(Ra.record_id == "A1") = 2900;
            pa = table(Ra.record_id, moved, newf, (1:height(Ra))', zeros(height(Ra), 1), ...
                VariableNames=["record_id", "moved", "new_freq_mhz", "switch_seq", "released"]);
            Rb = cpsat_nc_stage_b_rev1([], Ra, pa, ma, c2);
            testCase.verifyEqual(Rb.step(Rb.record_id == "B2"), 0);
            testCase.verifyEqual(Rb.w_keep(Rb.record_id == "B2"), 0);
            testCase.verifyEqual(Rb.w_keep(Rb.step == 0), zeros(nnz(Rb.step == 0), 1));
        end

        function hybridEndToEnd(testCase)
            % Both stages with the hybrid goal and two records for radar B1
            % (B1 2850, B2 2870 MHz, no row between them). By hand: the run
            % finishes with no failing rows, and B2, which nothing limits,
            % keeps its frequency (released 0).
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            [~, gmf2, set2] = testCase.two_freq_inputs();
            d = testCase.tmp;
            writetable(gmf2, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=set2, step1_phase="n1", step2_phase="n2", out_root=d);
            [~, run_id] = fileparts(run_dir);
            plan = readtable(fullfile(run_dir, "plan_" + run_id + ".csv"), TextType="string");
            testCase.verifyEqual(plan.released(plan.radar_id == "B2"), 0);
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "failing 0")));
        end

        function flexGoalsInStageA(testCase)
            % flex_goals cross_agency_then_waves (Nick, December 17, 2026):
            % stage A gets two levels after every other goal: fewest rules
            % across agencies (weight on each ATC mover, the radars whose
            % new frequency stage A sets), then fewest waves (ATC movers).
            % By hand: the stage A records carry L<k>_w_cross and
            % L<k+1>_w_waves = 1 on the ATC movers (A1, B1; A2 is released)
            % and xg_group = agency; stage A has two more levels than
            % without; the plan still passes the check.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            g = testCase.gmf;
            g.agency = ["FAA"; "FAA"; "Air Force"; "Commerce"; "Commerce"; "Commerce"];
            writetable(g, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            L = readlines(fullfile(d, "cpsat_settings_rev1.csv"), EmptyLineRule="skip");
            n_levels = zeros(1, 2);
            for k = 1:2
                f = fullfile(d, "f" + k + ".csv");
                writelines([L; repmat("flex_goals,cross_agency_then_waves", k - 1, 1)], f);
                run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                    settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", ...
                    out_root=fullfile(d, "r" + k));
                [~, rid] = fileparts(run_dir);
                J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + rid + ".json")));
                n_levels(k) = numel(J.stage_a.levels);
                txt = readlines(fullfile(run_dir, "run_summary.txt"));
                testCase.verifyTrue(any(contains(txt, "failing 0")));
            end
            testCase.verifyEqual(n_levels(2), n_levels(1) + 2);
            Ra = readtable(fullfile(run_dir, "records_" + rid + "_stage_a.csv"), TextType="string");
            v = string(Ra.Properties.VariableNames);
            wc = v(endsWith(v, "_w_cross")); ww = v(endsWith(v, "_w_waves"));
            testCase.verifyEqual(numel(wc), 1); testCase.verifyEqual(numel(ww), 1);
            kc = str2double(extractBetween(wc, "L", "_")); kw = str2double(extractBetween(ww, "L", "_"));
            testCase.verifyEqual(kw, kc + 1);
            testCase.verifyEqual(sort(Ra.record_id(string(Ra.(wc)) == "1")), ["A1"; "B1"]);
            testCase.verifyEqual(Ra.xg_group(Ra.record_id == "B1"), "Air Force");
            testCase.verifyTrue(any(contains(txt, "flexibility goals: cross_agency_then_waves")));
        end

        function flexGoalsSetting(testCase)
            % Absent: off. A bad value stops.
            testCase.verifyEqual(testCase.c.flex_goals, "off");
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            L = readlines(f, EmptyLineRule="skip");
            writelines([L; "flex_goals,sometimes"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function marginInStageB(testCase)
            % Margin 1 MHz on: the stricter list flags B1-N2 and N2-N3
            % (no hard rows). Both have a NEXRAD end, so both go to stage B;
            % with margin_rank before_floor, both are met (by hand: NEXRAD
            % have 2900-3100 MHz, so N2 and N3 can sit on two channels at
            % least 1 MHz apart and away from B1's channel). With rank last,
            % see below.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            ev = fullfile(d, "ev.csv");
            writetable(table(["B1"; "N2"], ["N2"; "N3"], [4; NaN], VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), ev);
            L = readlines(fullfile(d, "cpsat_settings_rev1.csv"), EmptyLineRule="skip");
            for rank = ["last", "before_floor"]
                f = fullfile(d, "m_" + rank + ".csv");
                writelines([L; "margin_mhz,1"; "margin_case,strict"; "margin_rank," + rank], f);
                run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                    settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", ...
                    out_root=fullfile(d, rank), margin_eval_file=ev);
                [~, rid] = fileparts(run_dir);
                M = readtable(fullfile(run_dir, "margin_" + rid + ".csv"), TextType="string");
                testCase.verifyEqual(sort(M.stage), ["B"; "B"]);
                nn = M.a == "N2" & M.b == "N3";
                if rank == "last"
                    % The floor level comes first: every NEXRAD at 2900 MHz
                    % (0 MHz above the floor), so N2 and N3 share 2900 and
                    % their margin can't be met without costing it.
                    testCase.verifyEqual(double(M.met(nn)), 0);
                else
                    testCase.verifyEqual(double(M.met), [1; 1]);
                end
                txt = readlines(fullfile(run_dir, "run_summary.txt"));
                testCase.verifyTrue(any(contains(txt, "2 pairs (0 stage A, 2 stage B)")));
                testCase.verifyTrue(any(contains(txt, "failing 0")));
            end
        end

        function insertLevelMovesLaterLevels(testCase)
            % By hand: levels 3, 4, 5 with a new level at 4 become 3, 5, 6;
            % values stay with their level, other columns don't change.
            R = table("A", 7, "10", "1", "20", "1", "30", VariableNames=["record_id", "step", "L3_below_mhz", ...
                "L4_below_mhz", "L4_w_below", "L5_over_mhz", "L10_w_cross"]);
            Q = cpsat_insert_level_rev1([], R, 4);
            testCase.verifyEqual(string(Q.Properties.VariableNames), ["record_id", "step", "L3_below_mhz", ...
                "L5_below_mhz", "L5_w_below", "L6_over_mhz", "L11_w_cross"]);
            testCase.verifyEqual(Q{1, 3:7}, R{1, 3:7});
            % a level after every other one changes nothing; level 2 isn't an extra level
            testCase.verifyEqual(cpsat_insert_level_rev1([], R, 11), R);
            testCase.verifyError(@() cpsat_insert_level_rev1([], R, 2), "MATLAB:validators:mustBeGreaterThanOrEqual");
        end

        function marginFirstNeedsTheBaseline(testCase)
            % margin_rank same_family_first is defined only for the two-stage baseline.
            T = read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            T = [T; cell2table({"margin_mhz", "1"; "margin_case", "strict"; "margin_rank", "same_family_first"}, VariableNames=T.Properties.VariableNames)];
            f = fullfile(testCase.tmp, "first.csv"); writetable(T, f);
            testCase.verifyEqual(read_cpsat_settings_rev1([], f).margin_rank, "same_family_first");
            T.value(T.setting == "baseline") = "standard";
            writetable(T, f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function marginFirstBeatsTheGuardBand(testCase)
            % ATC band cut to one channel above the 2820 MHz threshold:
            % 2819-2820 MHz. B1 sits at 2720 MHz today, so it must move like
            % A1. A1 and B1 need no hard separation here and the stricter
            % list flags them. By hand:
            %   before_floor: level 4 (threshold 2820) puts both ATC at
            %     2820, so they share it and the margin (0 of 1) loses;
            %   same_family_first: the margin comes before that level, so one ATC is at
            %     2819 and the other at 2820 (1 of 1 met, 1 ATC below 2820).
            % N2-N3 (NEXRAD, stage B) is met in both. The flexibility goals
            % still come last: with either rank, stage A solves the same number
            % of levels.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            g = testCase.gmf;
            g.agency = ["FAA"; "FAA"; "Air Force"; "Commerce"; "Commerce"; "Commerce"];
            g.gmf_freq_mhz(g.gmf_serial == "B1") = 2720;
            writetable(g, fullfile(d, "clean.csv"));
            keep = ~(ismember(testCase.lb.tx_gmf_serial, ["A1", "B1"]) & ismember(testCase.lb.rx_gmf_serial, ["A1", "B1"]));
            writetable(testCase.lb(keep, :), fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            ev = fullfile(d, "ev.csv");
            writetable(table(["A1"; "N2"], ["B1"; "N3"], [4; 4], VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), ev);
            T = read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            T.value(T.setting == "atc_band_mhz") = "2819-2820";
            T.value(T.setting == "nc_guard_thresholds_mhz") = "2820";
            n_levels = zeros(1, 2);
            ranks = ["before_floor", "same_family_first"];
            for k = 1:2
                X = [T; cell2table({"margin_mhz", "1"; "margin_case", "strict"; "margin_rank", ranks(k); ...
                    "flex_goals", "cross_agency_then_waves"}, VariableNames=T.Properties.VariableNames)];
                f = fullfile(d, "r" + k + ".csv"); writetable(X, f);
                run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                    settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", ...
                    out_root=fullfile(d, "o" + k), margin_eval_file=ev);
                [~, rid] = fileparts(run_dir);
                M = readtable(fullfile(run_dir, "margin_" + rid + ".csv"), TextType="string");
                P = readtable(fullfile(run_dir, "plan_" + rid + ".csv"), TextType="string");
                J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + rid + ".json")));
                n_levels(k) = numel(J.stage_a.levels);
                fa = sort(P.new_freq_mhz(ismember(P.radar_id, ["A1", "B1"])));
                testCase.verifyEqual(double(M.met(M.stage == "B")), 1);
                testCase.verifyEqual(double(M.met(M.stage == "A")), k - 1);
                testCase.verifyEqual(fa, [2821 - k; 2820]);
                txt = readlines(fullfile(run_dir, "run_summary.txt"));
                testCase.verifyTrue(any(contains(txt, "failing 0")));
            end
            testCase.verifyEqual(n_levels(2), n_levels(1));
            % level 4 is the margin (1 pair met), then the 2820 MHz threshold (1 ATC below it)
            lv = [J.stage_a.levels.level];
            testCase.verifyEqual(J.stage_a.levels(lv == 4).objective, 1);
            testCase.verifyEqual(J.stage_a.levels(lv == 5).objective, -1);
            testCase.verifyTrue(any(contains(txt, "rank same_family_first")));
            testCase.verifyTrue(any(contains(txt, "ATC-ATC 1 of 1, NEXRAD-NEXRAD 1 of 1")));
        end

        function goalLevelsAsWritten(testCase)
            % The exact goal levels handed to the solver, per rank. One
            % guard band threshold (2820). Flagged: A1-B1 (ATC to ATC),
            % N2-N3 (NEXRAD to NEXRAD), and A1 with N2, whose serial here
            % (A0) sorts before A1's. By hand, stage A without a margin has
            % level 3 (NEXRAD clear), 4 (below 2820), 5 (over 3020):
            %   same_family_first: A margin 4, below 5, over 6, flex 7 8;
            %     B margin 4 (ATC), 5 (NEXRAD), 6 (unlike), floor 7
            %   before_floor: A margin 6, flex 7 8; B margin 4, floor 5
            %   last:         A margin 6, flex 7 8; B margin 5, floor 4
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            g = testCase.gmf;
            g.agency = ["FAA"; "FAA"; "Air Force"; "Commerce"; "Commerce"; "Commerce"];
            g.gmf_serial(g.gmf_serial == "N2") = "A0";
            writetable(g, fullfile(d, "clean.csv"));
            keep = ~(ismember(testCase.lb.tx_gmf_serial, ["A1", "B1"]) & ismember(testCase.lb.rx_gmf_serial, ["A1", "B1"]));
            writetable(testCase.lb(keep, :), fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            ev = fullfile(d, "ev.csv");
            writetable(table(["A1"; "A0"; "A1"], ["B1"; "N3"; "A0"], [4; 4; 4], VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), ev);
            T = read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            T.value(T.setting == "nc_guard_thresholds_mhz") = "2820";
            ranks = ["same_family_first", "before_floor", "last"];
            soft_a = [4 6 6]; below_a = [5 4 4]; over_a = [6 5 5];
            soft_b = {[4 5 6], [4 4], [5 5]};    % ATC, NEXRAD, unlike; the older ranks give stage B no ATC pair
            floor_b = [7 5 4];
            for k = 1:3
                X = [T; cell2table({"margin_mhz", "1"; "margin_case", "strict"; "margin_rank", ranks(k); ...
                    "flex_goals", "cross_agency_then_waves"}, VariableNames=T.Properties.VariableNames)];
                f = fullfile(d, "g" + k + ".csv"); writetable(X, f);
                run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                    settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", ...
                    out_root=fullfile(d, "q" + k), margin_eval_file=ev);
                [~, rid] = fileparts(run_dir);
                va = string(readtable(fullfile(run_dir, "records_" + rid + "_stage_a.csv"), TextType="string").Properties.VariableNames);
                vb = string(readtable(fullfile(run_dir, "records_" + rid + ".csv"), TextType="string").Properties.VariableNames);
                lev = @(v, tail) str2double(extractBetween(v(endsWith(v, tail) & startsWith(v, "L")), "L", "_"));
                testCase.verifyEqual(lev(va, "_below_mhz"), [3 below_a(k)]);
                testCase.verifyEqual(lev(va, "_over_mhz"), over_a(k));
                testCase.verifyEqual([lev(va, "_w_cross"), lev(va, "_w_waves")], [7 8]);
                testCase.verifyEqual(lev(vb, "_over_mhz"), floor_b(k));
                SA = readtable(fullfile(run_dir, "work_stage_a", "soft_rows.csv"), TextType="string");
                testCase.verifyEqual(SA.level, soft_a(k));
                SB = readtable(fullfile(run_dir, "work", "soft_rows.csv"), TextType="string");
                testCase.verifyEqual(sort(SB.level)', soft_b{k});
                M = readtable(fullfile(run_dir, "margin_" + rid + ".csv"), TextType="string");
                testCase.verifyEqual(M.pair_type(M.a == "A0" & M.b == "A1"), "ATC-NEXRAD");
                if k == 1
                    testCase.verifyEqual(SB.level(SB.a == "A0" & SB.b == "N3"), 5);
                    testCase.verifyEqual(SB.level(SB.a == "A0" & SB.b == "A1"), 6);
                end
                txt = readlines(fullfile(run_dir, "run_summary.txt"));
                testCase.verifyTrue(any(startsWith(txt, "goals not solved") & endsWith(txt, ": none")));
            end
        end

        function pairsFirstLevels(testCase)
            % margin_rank pairs_first: ATC to ATC, NEXRAD to NEXRAD, then
            % unlike pairs, all before the guard band levels in stage A and
            % before the NEXRAD goals in stage B. Inputs as in
            % goalLevelsAsWritten; by hand:
            %   stage A: 3 clear, 4 5 6 margin, 7 below 2820, 8 over 3020
            %   stage B: 3 4 5 margin, 6 most at or below 3000, 7 floor
            testCase.assumeTrue(has_ortools(), "no ortools");
            run_dir = testCase.run_with(["margin_mhz", "1"; "margin_case", "strict"; "margin_rank", "pairs_first"], true);
            [~, rid] = fileparts(run_dir);
            va = string(readtable(fullfile(run_dir, "records_" + rid + "_stage_a.csv"), TextType="string").Properties.VariableNames);
            vb = string(readtable(fullfile(run_dir, "records_" + rid + ".csv"), TextType="string").Properties.VariableNames);
            lev = @(v, tail) str2double(extractBetween(v(endsWith(v, tail) & startsWith(v, "L")), "L", "_"));
            testCase.verifyEqual(lev(va, "_below_mhz"), [3 7]);
            testCase.verifyEqual(lev(va, "_over_mhz"), 8);
            testCase.verifyEqual(lev(vb, "_below_mhz"), 6);
            testCase.verifyEqual(lev(vb, "_over_mhz"), 7);
            want = dictionary(["A1-B1", "A0-N3", "A0-A1"], [1 2 3]);    % ATC, NEXRAD, unlike
            for q = ["work_stage_a", "work"; "3", "2"]    % folder; the level before the margin
                So = readtable(fullfile(run_dir, q(1), "soft_rows.csv"), TextType="string");
                testCase.verifyEqual(So.level, want(So.a + "-" + So.b) + str2double(q(2)));
                testCase.verifyEqual(height(So), 3);
            end
        end

        function pairsFirstNeedsTheBaseline(testCase)
            f = testCase.settings_with(["margin_mhz", "1"; "margin_case", "strict"; "margin_rank", "pairs_first"]);
            testCase.verifyEqual(read_cpsat_settings_rev1([], f).margin_rank, "pairs_first");
            f = testCase.settings_with(["margin_mhz", "1"; "margin_case", "strict"; "margin_rank", "pairs_first"], "standard");
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function wavesLastSetting(testCase)
            % Absent: false. Needs mixed waves. A bad value stops.
            testCase.verifyFalse(testCase.c.waves_last);
            testCase.verifyTrue(read_cpsat_settings_rev1([], testCase.settings_with(["waves_last", "true"])).waves_last);
            testCase.verifyError(@() read_cpsat_settings_rev1([], testCase.settings_with(["waves_last", "maybe"])), "retune:cpsatSettings");
            testCase.verifyError(@() read_cpsat_settings_rev1([], testCase.settings_with(["waves_last", "true"; ...
                "switch_waves_phase_order", "true"])), "retune:cpsatSettings");
            testCase.verifyTrue(ismember("waves_last", cpsat_optional_settings_rev1([])));
            T = read_settings(testCase.settings_with(["waves_last", "true"]));
            T.value(T.setting == "nc_stage_b_mode") = "ordered";    % a NEXRAD could wait for an ATC radar
            f = fullfile(testCase.tmp, "ob.csv"); writetable(T, f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function stageCRecords(testCase)
            % Stage C: the ATC keep their stage A ranges (step 2), the
            % NEXRAD their stage B ranges (step 1). Levels by hand, for stage A
            % 3 clear, 4 5 6 below 2810 2820 2830, 7 over 3020, 8 cross and
            % stage B 3 at or below 3000, 4 soft pair, 5 floor:
            %   3 4 5 below, 6 at or below 3000, 7 soft pair, 8 floor,
            %   9 cross (every mover; after the soft pair, which can add a
            %   rule: red team 2026-12-31 RT-01), 10 waves (every mover).
            [P, E] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, testCase.c);
            [Ra, m] = cpsat_nc_stage_a_rev1([], R, P, E, m, testCase.c);
            Ra.xg_group = repmat("X", height(Ra), 1);
            Ra.L8_w_cross = repmat("", height(Ra), 1); Ra.L8_w_cross(m.atc & Ra.step > 0) = "1";
            newf = Ra.current_freq_mhz; newf(Ra.record_id == "A1") = 2900;
            pa = table(Ra.record_id, double(Ra.record_id == "A1"), newf, zeros(height(Ra), 1), ...
                VariableNames=["record_id", "moved", "new_freq_mhz", "released"]);
            Rb = cpsat_insert_level_rev1([], cpsat_nc_stage_b_rev1([], Ra, pa, m, testCase.c), 4);
            soft = table("N2", "N3", 1, 1, 4, VariableNames=["a", "b", "soft_mhz", "w_soft", "level"]);
            [Rc, sc, lc] = cpsat_nc_stage_c_rev1([], Ra, Rb, soft, m);
            v = string(Rc.Properties.VariableNames);
            lev = @(tail) str2double(extractBetween(v(endsWith(v, tail) & startsWith(v, "L")), "L", "_"));
            testCase.verifyEqual(lev("_below_mhz"), [3 4 5 6]);
            testCase.verifyEqual(lev("_over_mhz"), 8);
            testCase.verifyEqual([lev("_w_cross"), lev("_w_waves")], [9 10]);
            testCase.verifyEqual([sc.level, lc.cross, lc.waves], [7 9 10]);
            testCase.verifyEmpty(lev("_short_mhz"));
            mvr = Rc.step > 0;
            testCase.verifyEqual(string(Rc.L10_w_waves) == "1", mvr);
            testCase.verifyEqual(string(Rc.L9_w_cross) == "1", mvr);
            ia = Rc.record_id == "B1"; in = Rc.record_id == "N1";
            testCase.verifyEqual([Rc.step(ia), Rc.cand_lo_mhz(ia), Rc.cand_hi_mhz(ia)], [2, Ra.cand_lo_mhz(ia), Ra.cand_hi_mhz(ia)]);
            testCase.verifyEqual([Rc.step(in), Rc.cand_lo_mhz(in), Rc.cand_hi_mhz(in)], [1, 2900, 3100]);
        end

        function stageCKeepsHalfARadarFixed(testCase)
            % Two records of radar B1 (B1, B2). Stage B fixed B1 (step 0) and
            % can still move B2: in stage C B1 stays fixed too, with no keep
            % weight. By hand: B1 step 0, B2 step 2.
            [c2, gmf2] = testCase.two_freq_inputs();
            [P, E] = cpsat_problem_rev1([], gmf2, testCase.lb, testCase.ga, c2, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, c2);
            [Ra, m] = cpsat_nc_stage_a_rev1([], R, P, E, m, c2);
            Ra.L8_w_cross = repmat("1", height(Ra), 1);
            i1 = find(Ra.record_id == "B1"); i2 = find(Ra.record_id == "B2");
            testCase.assumeTrue(all(Ra.step([i1 i2]) > 0));
            pa = table(Ra.record_id, zeros(height(Ra), 1), Ra.current_freq_mhz, double(Ra.record_id == "B2"), ...
                VariableNames=["record_id", "moved", "new_freq_mhz", "released"]);    % stage A released B2
            Rb = cpsat_nc_stage_b_rev1([], Ra, pa, m, c2);
            testCase.verifyEqual([Rb.step(i1), Rb.step(i2)], [0 2]);
            Rc = cpsat_nc_stage_c_rev1([], Ra, Rb, table(), m);
            testCase.verifyEqual([Rc.step(i1), Rc.step(i2)], [0 2]);
            testCase.verifyEqual(Rc.w_keep(i1), 0);
        end

        function stageCFailureKeepsStageB(testCase)
            % A stage C that can't run (its folder's name is taken by a
            % file) leaves the stage B plan, a warning, and a summary line.
            testCase.assumeTrue(has_ortools(), "no ortools");
            f = testCase.settings_with(["waves_last", "true"; "flex_goals", "cross_agency_then_waves"]);
            g = testCase.gmf; g.agency = repmat("X", height(g), 1);
            d = testCase.tmp;
            writetable(g, fullfile(d, "clean.csv")); writetable(testCase.lb, fullfile(d, "lb.csv")); writetable(testCase.ga, fullfile(d, "ga.csv"));
            shadow = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            writelines(["function varargout = cpsat_nc_stage_c_rev1(varargin)"; "[varargout{1:nargout}] = deal(varargin{2}, table(""no"", ""no"", 1, 1, 3, VariableNames=[""a"", ""b"", ""soft_mhz"", ""w_soft"", ""level""]), struct(cross=NaN, waves=NaN));"; "end"], ...
                fullfile(shadow, "cpsat_nc_stage_c_rev1.m"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(shadow));
            run_dir = testCase.verifyWarning(@() retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", out_root=fullfile(d, "sc")), "retune:cpsatStageC");
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "stage C failed")));
            testCase.verifyTrue(any(startsWith(txt, "goals not solved") & contains(txt, "stage C (switch waves)")));
            [~, rid] = fileparts(run_dir);
            B = readtable(fullfile(run_dir, "plan_" + rid + "_stage_b.csv")); C = readtable(fullfile(run_dir, "plan_" + rid + ".csv"));
            testCase.verifyEqual(C.new_freq_mhz, B.new_freq_mhz);
        end

        function wavesLastEndToEnd(testCase)
            % With waves_last: stage A solves no wave level; a last solve
            % (stage C) holds every other goal at the stage A and B plan's
            % values and solves the waves. By hand: the ATC counts, the NEXRAD
            % count and megahertz of the plan equal the run's stage B plan;
            % every NEXRAD that moves switches before every ATC (steps
            % clear); the wave count isn't above stage B's.
            testCase.assumeTrue(has_ortools(), "no ortools");
            for mr = [false true]
                x = ["waves_last", "true"];
                if mr, x = [x; "margin_mhz", "1"; "margin_case", "strict"; "margin_rank", "pairs_first"]; end %#ok<AGROW> two passes
                run_dir = testCase.run_with(x, mr);
                [~, rid] = fileparts(run_dir);
                J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + rid + ".json")));
                va = string(readtable(fullfile(run_dir, "records_" + rid + "_stage_a.csv"), TextType="string").Properties.VariableNames);
                testCase.verifyFalse(any(endsWith(va, "_w_waves")));
                testCase.verifyTrue(any(endsWith(va, "_w_cross")));
                ls = J.stage_c.levels;
                testCase.verifyEqual(unique(string({ls(1:end-1).status})), "HELD");
                testCase.verifyEqual(string(ls(end).status), "OPTIMAL");
                B = readtable(fullfile(run_dir, "plan_" + rid + "_stage_b.csv"), TextType="string");
                C = readtable(fullfile(run_dir, "plan_" + rid + ".csv"), TextType="string");
                atc = C.family == "ATC"; nex = ~atc;
                for t = [2810 2820 2830]
                    testCase.verifyLessThanOrEqual(nnz(C.new_freq_mhz(atc) < t), nnz(B.new_freq_mhz(atc) < t));
                end
                testCase.verifyLessThanOrEqual(nnz(C.new_freq_mhz(nex) > 3000), nnz(B.new_freq_mhz(nex) > 3000));
                testCase.verifyLessThanOrEqual(sum(max(C.new_freq_mhz(nex) - 2900, 0)), sum(max(B.new_freq_mhz(nex) - 2900, 0)));
                txt = readlines(fullfile(run_dir, "run_summary.txt"));
                testCase.verifyTrue(any(contains(txt, "failing 0")));
                testCase.verifyTrue(any(startsWith(txt, "status: OPTIMAL (stage A OPTIMAL, stage B OPTIMAL, stage C OPTIMAL)")));
                testCase.verifyTrue(any(startsWith(txt, "goals not solved") & endsWith(txt, ": none")));
                testCase.verifyTrue(any(contains(txt, "waves_last") & contains(txt, "HELD") == false));
                sq = C.switch_seq; mvd = C.new_freq_mhz ~= C.current_freq_mhz;
                testCase.verifyLessThan(max(sq(mvd & nex)), min(sq(mvd & atc)));
            end
        end

        function movedCountsNewFrequencies(testCase)
            % "records moved" counts records whose frequency changes, the
            % same count as the plan file's.
            testCase.assumeTrue(has_ortools(), "no ortools");
            run_dir = testCase.run_with(strings(0, 2), false);
            [~, rid] = fileparts(run_dir);
            C = readtable(fullfile(run_dir, "plan_" + rid + ".csv"), TextType="string");
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            n = str2double(extractBetween(txt(startsWith(txt, "records moved:")), "records moved: ", ";"));
            testCase.verifyEqual(n, nnz(C.new_freq_mhz ~= C.current_freq_mhz & C.released == 0));
        end

        function unsolvedLevelsAreNamed(testCase)
            % Levels 3, 4 (margin), 5 (below 2820), 6 (cross-agency rules).
            % Level 5 stopped without a plan, so 6 was never tried: both are
            % named. Level 7 has its weight on a record that doesn't move
            % and level 8's pair has no mover: the solver drops both.
            R = table(["A"; "B"], [2; 0], ["1"; ""], ["2900"; ""], ["1"; ""], ["2820"; ""], ["1"; ""], [""; "1"], ...
                VariableNames=["record_id", "step", "L3_w_below", "L3_below_mhz", "L5_w_below", "L5_below_mhz", "L6_w_cross", "L7_w_waves"]);
            soft = table(["A"; "B"], ["B"; "C"], [4; 8], VariableNames=["a", "b", "level"]);
            lv = struct(level={3, 4, 5}, status={'OPTIMAL', 'FEASIBLE', 'UNKNOWN'});
            testCase.verifyEqual(cpsat_unsolved_levels_rev1([], R, soft, lv), ...
                ["level 5 (records below 2820 MHz)"; "level 6 (switch rules across agencies)"]);
            lv = struct(level={3, 4, 5, 6}, status={'OPTIMAL', 'FEASIBLE', 'OPTIMAL', 'OPTIMAL'});
            testCase.verifyEmpty(cpsat_unsolved_levels_rev1([], R, soft, lv));
            testCase.verifyEmpty(cpsat_unsolved_levels_rev1([], R(:, 1:2), table(), struct(level={}, status={})));
        end

        function marginOrderInStageB(testCase)
            % NEXRAD to NEXRAD before ATC to NEXRAD. Both ATC (A1, B1; B1
            % at 2720 today) take 2899 or 2900 MHz, and the guard band goal
            % (fewest below 2900) puts both at 2900; every NEXRAD takes 2900 or 2901 MHz (N3
            % sits at 2860 today, so it moves). Flagged: N2-N3 and each of
            % N2, N3 with each of A1, B1 (5 pairs). By hand:
            %   N2 and N3 both at 2901: 4 mixed pairs met, N2-N3 not (4);
            %   one at 2900, one at 2901: N2-N3 and 2 mixed pairs met (3).
            % before_floor counts pairs, so it takes the first;
            % same_family_first takes the second.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            g = testCase.gmf;
            g.gmf_freq_mhz(g.gmf_serial == "N3") = 2860;
            g.gmf_freq_mhz(g.gmf_serial == "B1") = 2720;
            writetable(g, fullfile(d, "clean.csv"));
            lb1 = testCase.lb(1:2, :);    % A1-N1 only, 1 MHz: N1 at 2901
            lb1.delta_f_required_mhz(:) = 1;
            writetable(lb1, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            ev = fullfile(d, "ev.csv");
            writetable(table(["N2"; "A1"; "B1"; "A1"; "B1"], ["N3"; "N2"; "N2"; "N3"; "N3"], 4 * ones(5, 1), ...
                VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), ev);
            T = read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            T.value(T.setting == "atc_band_mhz") = "2899-2900";
            T.value(T.setting == "nc_guard_thresholds_mhz") = "2900";
            T.value(T.setting == "nc_nexrad_band_mhz") = "2900-2901";
            ranks = ["before_floor", "same_family_first"];
            met = [0 4; 1 2];    % N2-N3, mixed
            fq = [2901 2901; 2900 2901];
            for k = 1:2
                X = [T; cell2table({"margin_mhz", "1"; "margin_case", "strict"; "margin_rank", ranks(k)}, VariableNames=T.Properties.VariableNames)];
                f = fullfile(d, "r" + k + ".csv"); writetable(X, f);
                run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                    settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", ...
                    out_root=fullfile(d, "o" + k), margin_eval_file=ev);
                [~, rid] = fileparts(run_dir);
                M = readtable(fullfile(run_dir, "margin_" + rid + ".csv"), TextType="string");
                P = readtable(fullfile(run_dir, "plan_" + rid + ".csv"), TextType="string");
                nn = M.pair_type == "NEXRAD-NEXRAD";
                testCase.verifyEqual([sum(M.met(nn)), sum(M.met(~nn))], met(k, :));
                testCase.verifyEqual(unique(M.pair_type(~nn)), "ATC-NEXRAD");
                testCase.verifyEqual(sort(P.new_freq_mhz(ismember(P.radar_id, ["N2", "N3"])))', fq(k, :));
            end
        end
    end

    methods (Access = private)
        function f = settings_with(testCase, kv, baseline)
            % The fixture's settings with rows added (and another baseline).
            T = read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            if nargin > 2, T.value(T.setting == "baseline") = baseline; end
            T = [T; table(kv(:, 1), kv(:, 2), VariableNames=["setting", "value"])];
            f = string(tempname(testCase.tmp)) + ".csv"; writetable(T, f);
        end

        function run_dir = run_with(testCase, kv, margin)
            % One run with flexibility goals and the settings kv. margin:
            % N2 is named A0, A1-B1 has no hard row, and the strict list
            % flags A1-B1, A0-N3 and A1-A0; one guard band threshold.
            d = string(tempname(testCase.tmp)); mkdir(d);
            g = testCase.gmf; lb1 = testCase.lb;
            g.agency = ["FAA"; "FAA"; "Air Force"; "Commerce"; "Commerce"; "Commerce"];
            ev = "";
            f = testCase.settings_with([kv; "flex_goals", "cross_agency_then_waves"]);
            if margin
                g.gmf_serial(g.gmf_serial == "N2") = "A0";
                lb1 = lb1(~(ismember(lb1.tx_gmf_serial, ["A1", "B1"]) & ismember(lb1.rx_gmf_serial, ["A1", "B1"])), :);
                ev = fullfile(d, "ev.csv");
                writetable(table(["A1"; "A0"; "A1"], ["B1"; "N3"; "A0"], [4; 4; 4], VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), ev);
                T = read_settings(f); T.value(T.setting == "nc_guard_thresholds_mhz") = "2820"; writetable(T, f);
            end
            writetable(g, fullfile(d, "clean.csv")); writetable(lb1, fullfile(d, "lb.csv")); writetable(testCase.ga, fullfile(d, "ga.csv"));
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", ...
                out_root=fullfile(d, "out"), margin_eval_file=ev);
        end

        function [c2, gmf2, f] = two_freq_inputs(testCase)
            % The baseline inputs with B2 (a second frequency of radar B1)
            % and the hybrid settings: two frequencies kept where possible.
            gmf2 = [testCase.gmf; table("B2", "ATC", "ASR-9", 2, "L2", 2870, "XX", ...
                VariableNames=testCase.gmf.Properties.VariableNames)];
            T = read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            for kv = ["hybrid" "true"; "single_freq_atc" "false"; "release_first" "false"]'
                T.value(T.setting == kv(1)) = kv(2);
            end
            f = fullfile(testCase.tmp, "cpsat_settings_two_freq.csv");
            writetable(T, f);
            c2 = read_cpsat_settings_rev1([], f);
        end
    end

end

function T = read_settings(f)
% Every column as text, header on line 1 (readtable's header detection
% drops a first row whose value is text).
io = detectImportOptions(f, Delimiter=",");
io.VariableNamesLine = 1; io.DataLines = [2 Inf];
io = setvartype(io, "string");
T = readtable(f, io);

end

function tf = has_ortools()
% True when pyenv's Python has OR-Tools.
pe = pyenv;
[st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
tf = st == 0;
end
