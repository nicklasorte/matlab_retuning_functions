classdef test_retune_scenarios_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_SCENARIOS_REV1 The scenario runner: overrides, cases, checks, reuse, summary.
    %   Made-up laydown of test_cpsat_step3_rev1. Expected values by hand.

    properties
        tmp
        files
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            d = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            testCase.tmp = d;
            s = ["n1_move_family", "NEXRAD"; "n1_from_lo_mhz", "2700"; "n1_from_hi_mhz", "2800"; "n1_to_lo_mhz", "2800"; "n1_to_hi_mhz", "3000"
                "n2_move_family", "ATC"; "n2_from_lo_mhz", "2700"; "n2_from_hi_mhz", "2800"; "n2_to_lo_mhz", "2800"; "n2_to_hi_mhz", "2900"
                "n2_after", "n1"; "n1_search_order", "high_first"; "n2_search_order", "high_first"; "n1_optional_from_hi_mhz", "2800"
                "n2_optional_from_hi_mhz", "2800"; "n1_avoid_below_mhz", "2800"; "n2_avoid_below_mhz", "2810"; "raster_mhz", "1"
                "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"; "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
            writetable(table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]), fullfile(d, "ga.csv"));
            gmf = table(["A1"; "A2"; "B1"; "N1"; "N2"], ["ATC"; "ATC"; "ATC"; "NEXRAD"; "NEXRAD"], ...
                ["ASR-9"; "ASR-9"; "ASR-9"; "WSR-88D"; "WSR-88D"], [1; 1; 2; 3; 4], ["L1"; "L1"; "L2"; "L3"; "L4"], ...
                [2710; 2750; 2850; 2760; 2850], ["XX"; "XX"; "XX"; "XX"; "XX"], ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            writetable(gmf, fullfile(d, "clean.csv"));
            lb = table(["A1"; "N1"; "A1"; "B1"; "A2"], ["N1"; "A1"; "B1"; "A1"; "N1"], [30; 30; 20; 20; 50], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            writetable(lb, fullfile(d, "lb.csv"));
            % Case c1: A1-N1 needs 120 MHz both ways (A1 tops at 2900, N1
            % at 3000: at most 3000 - 2800 = 200, so 120 still fits).
            lb.delta_f_required_mhz(1:2) = 120;
            writetable(lb, fullfile(d, "lb_c1.csv"));
            v = ["atc_family", "ATC"; "nexrad_family", "NEXRAD"; "single_freq_atc", "true"; "keep_rule", "lowest_in_band"
                "keep_band_mhz", "2700-2800"; "release_first", "true"; "move_all_atc", "false"; "add_nexrad_band_mhz", "2800-2900"
                "core_band_mhz", "2700-2800"; "waterfall", "true"; "waterfall_band_mhz", "2700-2900"; "atc_band_mhz", "2800-2900"
                "nexrad_band_mhz", "2800-3000"; "avoid_below_mhz", "2810"; "bonus_at_mhz", "2900"; "w_core", "1000000"
                "w_bonus", "1000"; "w_below", "1"; "hybrid", "false"; "w_core_hybrid", "1000000000"; "w_keep_hybrid", "200000"
                "step_order", "none"; "must_move_optional", "false"; "goal2", "guard_nex_top"; "nexrad_soft_top_mhz", "3000"
                "w2_atc_guard", "1000000000"; "w2_nexrad_above", "100000"; "w2_nexrad_mhz_above", "1"; "mode", "ordered"
                "seconds", "20"; "workers", "2"; "max_rounds", "50"];
            writelines(["setting,value"; v(:, 1) + "," + v(:, 2)], fullfile(d, "cpsat.csv"));
            testCase.files = struct(gmf=fullfile(d, "clean.csv"), lb=fullfile(d, "lb.csv"), lb_c1=fullfile(d, "lb_c1.csv"), ...
                ga=fullfile(d, "ga.csv"), cpsat=fullfile(d, "cpsat.csv"));
        end
    end

    methods (Test)
        function runsEveryScenarioAndReusesFinishedOnes(testCase)
            % S1 baseline; S2 mode any; S3 case c1; S4 NEXRAD band
            % 2800-2850: N1 must clear A1 by 30 (A1 >= 2800 means N1 >=
            % 2830 or <= 2770... N1 in 2800-2850 and A1 in 2800-2900: A1 at
            % 2900, N1 at 2850 is 50 apart, fine): all four clear both core
            % records (A1, N1) with 0 failing rows.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,group,label,lb_case,ceiling_mhz,add_mhz,mode,nexrad_band_mhz,source"
                "S1,g,baseline,,,,,,test"
                "S2,g,any order,,,,any,,test"
                "S3,g,case c1,c1,,,,,test"
                "S4,g,narrow NEXRAD band,,,,,2800-2850,test"], sc);
            f = testCase.files;
            cases = table("c1", string(f.lb_c1), "", "criterion", VariableNames=["case_id", "lb_file", "eval_file", "purpose"]);
            out = fullfile(testCase.tmp, "out");
            run = @() retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, case_files=cases, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=out);
            sf = run();
            S = readtable(sf, TextType="string");
            testCase.verifyEqual(S.scenario, ["S1"; "S2"; "S3"; "S4"]);
            testCase.verifyEqual(S.status, repmat("ok", 4, 1));
            testCase.verifyEqual(S.core_cleared, [2; 2; 2; 2]);
            testCase.verifyEqual(S.check_failing, [0; 0; 0; 0]);
            testCase.verifyTrue(all(S.nexrad_max_mhz(4) <= 2850));
            testCase.verifyTrue(ismember("atc_below_2810", string(S.Properties.VariableNames)));
            % Every scenario has its histogram; one that's missing comes back with the kept run.
            png = arrayfun(@(r) string(fullfile(dir(fullfile(r, "plan_histogram_*.png")).folder, dir(fullfile(r, "plan_histogram_*.png")).name)), S.run_dir);
            testCase.verifyTrue(all(isfile(png)));
            delete(png(2));
            S = readtable(run(), TextType="string");     % second run keeps every scenario
            testCase.verifyTrue(isfile(png(2)));
            testCase.verifyEqual(S.status, repmat("ok (kept)", 4, 1));
        end

        function eachPlanGetsItsInterferenceCheck(testCase)
            % I/N before FDR 500 dB on A1>N1 and N1>A1, far past any FDR of
            % the fixture curves: both ordered pairs of the plan are above
            % +10 dB, at 2 radars. A kept scenario without the files gets
            % them; without config_dir the columns are NaN.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            L = retune_test_laydown_rev1(testCase, fullfile(testCase.tmp, "lay"));
            f = testCase.files;
            g = readtable(f.gmf, TextType="string");
            g.lat_deg = 40*ones(height(g), 1); g.lon_deg = -(100:99 + height(g))';
            writetable(g, f.gmf);
            x = [2; 2]; n = [NaN; NaN];
            writetable(table(["A1"; "N1"], ["N1"; "A1"], ["ASR-9"; "WSR-88D"], ["WSR-88D"; "ASR-9"], n, 25*x, 5*x, 250*x, n, 245*x, ...
                VariableNames=["tx_serial", "rx_serial", "tx_type", "rx_type", "delta_f_calculated_mhz", "delta_f_current_mhz", ...
                "in_db", "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"]), replace(f.lb, ".csv", "_evaluated.csv"));
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,label"; "S1,baseline"], sc);
            run = @(varargin) readtable(retune_scenarios_rev1([], varargin{:}, scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "oi")), TextType="string");
            S = run();
            testCase.verifyEqual(S.i_n_radars_above, NaN);
            S = run("config_dir", L.config_dir);
            testCase.verifyEqual(S.status, "ok (kept)");
            testCase.verifyEqual([S.i_n_radars_above, S.i_n_pairs_above, S.check_failing], [2, 2, 0]);
        end

        function aScenarioCanUseTheAtcBandEdges(testCase)
            % OFF is the sheet; ON keeps the ATC fundamental in 2801-2900
            % MHz: no ATC outside. Without config_dir nothing solves.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            L = retune_test_laydown_rev1(testCase, fullfile(testCase.tmp, "lay"));
            f = testCase.files;
            g = readtable(f.gmf, TextType="string");
            g.lat_deg = 40*ones(height(g), 1); g.lon_deg = -(100:99 + height(g))';
            writetable(g, f.gmf);
            n = [NaN; NaN];
            writetable(table(["A1"; "N1"], ["N1"; "A1"], ["ASR-9"; "WSR-88D"], ["WSR-88D"; "ASR-9"], n, [50; 50], [10; 10], [5; 5], n, n, ...
                VariableNames=["tx_serial", "rx_serial", "tx_type", "rx_type", "delta_f_calculated_mhz", "delta_f_current_mhz", ...
                "in_db", "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"]), replace(f.lb, ".csv", "_evaluated.csv"));
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,atc_emission_band_mhz,atc_edge_att_db,todays_separation_pairs"; "OFF,,,"; "ON,2801-2900,3,A1|B1"], sc);
            run = @(o, varargin) retune_scenarios_rev1([], varargin{:}, scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, o));
            testCase.verifyError(@() run("oe"), "retune:scenarios");
            testCase.verifyFalse(isfile(fullfile(testCase.tmp, "oe", "scenarios_summary.csv")));
            S = readtable(run("oe", "config_dir", L.config_dir), TextType="string");
            testCase.verifyEqual(S.status, ["ok"; "ok"]);
            testCase.verifyEqual(S.atc_outside_band, [NaN; 0]);
            testCase.verifyEqual(S.core_cleared, S.core_total);
            testCase.verifyEqual(S.core_edge_total, [NaN; 0]);      % no ATC is at 2800 MHz or the top edge
            % Changed emission curves solve ON again and keep OFF.
            f_e = fullfile(L.config_dir, "tx_emission_masks_rev1.csv");
            T = readlines(f_e, EmptyLineRule="skip");
            writelines([T; replace(T(end), extractBefore(T(end), ","), "OTHER")], f_e);
            S = readtable(run("oe", "config_dir", L.config_dir), TextType="string");
            testCase.verifyEqual(S.status, ["ok (kept)"; "ok"]);
        end

        function badColumnStopsBeforeAnySolve(testCase)
            % "speed" is neither a scenario field nor a CP-SAT setting.
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,speed"; "S1,fast"], sc);
            f = testCase.files;
            testCase.verifyError(@() retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "o")), ...
                "retune:scenarios");
            testCase.verifyFalse(isfolder(fullfile(testCase.tmp, "o", "S1")));
        end

        function badSettingValueStopsBeforeAnySolve(testCase)
            % S2 sets mode "fast": read_cpsat_settings_rev1 refuses it, so
            % nothing runs, S1 included.
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,mode"; "S1,"; "S2,fast"], sc);
            f = testCase.files;
            out = fullfile(testCase.tmp, "o2");
            testCase.verifyError(@() retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=out), "retune:scenarios");
            testCase.verifyFalse(isfile(fullfile(out, "scenarios_summary.csv")));
        end

        function unknownCaseAndDuplicateNamesStop(testCase)
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,lb_case"; "S1,c9"], sc);
            testCase.verifyError(@() retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "o3")), ...
                "retune:scenarios");
            writelines(["scenario"; "S1"; "S1"], sc);
            testCase.verifyError(@() retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "o4")), ...
                "retune:scenarios");
        end

        function screenCaseCantBeAScenarioLinkBudget(testCase)
            % A case marked screen (below the I/N floor, for margin pairs
            % only) can't be planned against.
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,lb_case"; "S1,c1"], sc);
            cases = table("c1", string(f.lb_c1), "", "screen", VariableNames=["case_id", "lb_file", "eval_file", "purpose"]);
            testCase.verifyError(@() retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, case_files=cases, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "o5")), ...
                "retune:scenarios");
        end

        function caseListNeedsPurpose(testCase)
            % Red team 2026-12-17 RT-02: a scenario lb_case with a case list
            % that has no purpose column stops (the screen-case guard can't
            % run without it).
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,lb_case"; "S1,c1"], sc);
            cases = table("c1", string(f.lb_c1), "", VariableNames=["case_id", "lb_file", "eval_file"]);
            testCase.verifyError(@() retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, case_files=cases, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "o6")), ...
                "retune:scenarios");
        end

        function summaryCountsEveryAtcBelowEachEdge(testCase)
            % Red team RT-03: atc_below_<t> counts every ATC record below t,
            % including any left in 2700-2800 MHz. Checked on S1 of the
            % fixture: recount from its plan.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario"; "S1"], sc);
            sf = retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, gmf_file=f.gmf, ...
                settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "o7"));
            S = readtable(sf, TextType="string");
            [~, rid] = fileparts(S.run_dir);
            P = readtable(fullfile(S.run_dir, "plan_" + rid + ".csv"), TextType="string");
            mv = P.new_freq_mhz ~= P.current_freq_mhz & P.released == 0;
            fin = P.current_freq_mhz; fin(mv) = P.new_freq_mhz(mv);
            atc = P.family == "ATC" & P.released == 0;
            testCase.verifyEqual(S.atc_below_2810, nnz(atc & fin < 2810));
        end

        function looserNeighborRunsFirstAndBounds(testCase)
            % S2 (case c1: A1-N1 needs 120 instead of 30, every other row the
            % same) names S1 (base) as its looser neighbor and comes first in
            % the sheet. By hand: S1 runs first; S2 is nested in S1, gets
            % S1's bounds, and ends with the same goal values as S2 run with
            % no neighbor (S3, same settings as S2). Both clear 2 of 2.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,lb_case,looser"; "S2,c1,S1"; "S1,,"; "S3,c1,"], sc);
            cases = table("c1", string(f.lb_c1), "", "criterion", VariableNames=["case_id", "lb_file", "eval_file", "purpose"]);
            out = fullfile(testCase.tmp, "o8");
            sf = retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, case_files=cases, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=out);
            S = readtable(sf, TextType="string");
            testCase.verifyEqual(S.scenario, ["S1"; "S2"; "S3"]);       % run order: looser first
            testCase.verifyTrue(all(S.waves >= 1));    % switch waves reach the summary
            testCase.verifyTrue(all(S.waves == cellfun(@(w) numel(split(string(w))), cellstr(string(S.wave_sizes)))));
            testCase.verifyEqual(S.core_cleared, [2; 2; 2]);
            testCase.verifyTrue(contains(S.neighbor_note(2), "nested"), S.neighbor_note(2));
            testCase.verifyGreaterThan(S.bounds_applied(2), 0);
            a = goal_values(S.run_dir(2)); b = goal_values(S.run_dir(3));
            testCase.verifyEqual(a, b, AbsTol=1e-3);    % json objectives carry float noise
        end

        function nestedInAnInfeasibleNeighborStops(testCase)
            % A neighbor folder that holds this run's own problem files but
            % no plan, with the solver status INFEASIBLE. By hand: nested
            % (same problem), so the run stops with
            % retune:cpsatImpliedInfeasible before solving.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            f = testCase.files;
            args = {"lb_file", f.lb, "gmf_file", f.gmf, "settings_file", f.ga, "cpsat_file", f.cpsat, ...
                "step1_phase", "n1", "step2_phase", "n2"};
            d = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(testCase.tmp, "o11"));
            [~, rid] = fileparts(d);
            fake = fullfile(testCase.tmp, "fake", rid);
            copyfile(d, fake);
            delete(fullfile(fake, "plan_*.csv"));
            delete(fullfile(fake, "cpsat_status_*.json"));
            for w = ["work", "work_stage_a"]
                if ~isfolder(fullfile(fake, w)), mkdir(fullfile(fake, w)); end
                writelines('{"status": "INFEASIBLE"}', fullfile(fake, w, "status.json"));
            end
            testCase.verifyError(@() retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(testCase.tmp, "o12"), ...
                neighbor_dir=fake), "retune:cpsatImpliedInfeasible");
            % Red team RT-06: the stopped run records INFEASIBLE in its own
            % work status, so a tighter run can imply from it in turn.
            d12 = dir(fullfile(testCase.tmp, "o12", "*_cpsat_*"));
            st = dir(fullfile(d12(end).folder, d12(end).name, "work*", "status.json"));
            testCase.verifyNotEmpty(st);
            J = jsondecode(fileread(fullfile(st(1).folder, st(1).name)));
            testCase.verifyEqual(string(J.status), "INFEASIBLE");
            % Red team RT-02: a neighbor solved by other solver code is not
            % used for bounds or infeasibility: it solves (no error).
            inp = dir(fullfile(fake, "inputs_*.json"));
            for q = 1:numel(inp)
                J = jsondecode(fileread(fullfile(inp(q).folder, inp(q).name)));
                J.solver = "other";
                writelines(jsonencode(J), fullfile(inp(q).folder, inp(q).name));
            end
            d13 = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(testCase.tmp, "o13"), neighbor_dir=fake);
            testCase.verifyTrue(contains(join(readlines(fullfile(d13, "run_summary.txt"))), "solver code differs"));
        end

        function idsWithAnUnknownLooserStopCleanly(testCase)
            % Red team RT-05: ids with a looser not in the sheet, or a cycle
            % through skipped scenarios, stop with retune:scenarios.
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            run = @(o) retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ids="S1", ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, o));
            writelines(["scenario,looser"; "S1,S9"], sc);
            testCase.verifyError(@() run("o14"), "retune:scenarios");
            writelines(["scenario,looser"; "S1,S2"; "S2,S3"; "S3,S2"], sc);
            testCase.verifyError(@() run("o15"), "retune:scenarios");
        end

        function idsSkipALooserToItsNearestChosenAncestor(testCase)
            % Chain S1 <- S2 <- S3; ids S1 and S3. By hand: S2 isn't run, so
            % S3 takes S1 (S2's own looser) as its neighbor; S1 has none.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            writelines(["scenario,looser"; "S1,"; "S2,S1"; "S3,S2"], sc);
            sf = retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ids=["S1", "S3"], ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, "o13"));
            S = readtable(sf, TextType="string");
            testCase.verifyEqual(S.scenario, ["S1"; "S3"]);
            testCase.verifyEqual(fillmissing(S.looser, "constant", ""), [""; "S1"]);
        end

        function looserMustExistWithoutCycles(testCase)
            f = testCase.files;
            sc = fullfile(testCase.tmp, "scen.csv");
            run = @(o) retune_scenarios_rev1([], scenarios_file=sc, cpsat_file=f.cpsat, lb_file=f.lb, ...
                gmf_file=f.gmf, settings_file=f.ga, step1_phase="n1", step2_phase="n2", out_root=fullfile(testCase.tmp, o));
            writelines(["scenario,looser"; "S1,S9"], sc);
            testCase.verifyError(@() run("o9"), "retune:scenarios");
            writelines(["scenario,looser"; "S1,S2"; "S2,S1"], sc);
            testCase.verifyError(@() run("o10"), "retune:scenarios");
        end

        function pipelineSettingRunScenarios(testCase)
            % Absent: false; "true": true; other text stops.
            base = ["separation_ceiling_mhz", "100"; "optional_in_db", "NaN"; "optional_separation_mhz", "1"
                "sync_off_axis_lo_deg", "90"; "sync_off_axis_hi_deg", "180"; "max_blocker_rounds", "1"; "dropped_margin_db", "50"
                "gain_el_step_deg", "0.05"; "gain_el_round_deg", "0.05"; "gain_el_pad_deg", "0.1"; "sync_check_dbi", "NaN"
                "step1_phase", "n1"; "step2_phase", "n2"; "unblock_phase", "n1"; "nexrad_pattern", "p"; "sync_variant", "s"
                "sync_check_type", "T"; "lb_in_kind", "k"; "lb_notes", "n"; "blocker_radar_types", "T"
                "blocker_band_phases", "NEXRAD=n1"; "whatif_bands_mhz", "2900-3000"; "gain_models", "T=m"; "sync_radar_types", "T"];
            f = fullfile(testCase.tmp, "ps.csv");
            w = @(v) writelines(["setting,value"; v(:, 1) + "," + v(:, 2)], f);
            w(base);
            testCase.verifyFalse(retune_pipeline_settings_rev1([], f).run_scenarios);
            w([base; "run_scenarios", "true"]);
            testCase.verifyTrue(retune_pipeline_settings_rev1([], f).run_scenarios);
            w([base; "run_scenarios", "yes"]);
            testCase.verifyError(@() retune_pipeline_settings_rev1([], f), "retune:pipelineSettings");
        end
    end
end

function v = goal_values(run_dir)
% The first goal's value and every level's value from a run's status.
[~, rid] = fileparts(run_dir);
J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + rid + ".json")));
v = J.objective;
if isfield(J, "levels") && ~isempty(J.levels)
    v = [v, [J.levels.objective]];
end
end
