classdef test_cpsat_step3_rev1 < matlab.unittest.TestCase
    %TEST_CPSAT_STEP3_REV1 CP-SAT step 3: problem, records, and one solve.
    %   Made-up records (families ATC and NEXRAD, made-up bands):
    %     A1  ATC  site 1  2710 MHz  } one radar
    %     A2  ATC  site 1  2750 MHz  }
    %     B1  ATC  site 2  2850 MHz
    %     N1  NEXRAD site 3 2760 MHz
    %     N2  NEXRAD site 4 2850 MHz
    %   Phase n1 moves NEXRAD in 2700-2800 into 2800-3000; phase n2 moves ATC
    %   in 2700-2800 into 2800-2900 after n1.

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
            testCase.gmf = table(["A1"; "A2"; "B1"; "N1"; "N2"], ["ATC"; "ATC"; "ATC"; "NEXRAD"; "NEXRAD"], ...
                ["ASR-9"; "ASR-9"; "ASR-9"; "WSR-88D"; "WSR-88D"], [1; 1; 2; 3; 4], ["L1"; "L1"; "L2"; "L3"; "L4"], ...
                [2710; 2750; 2850; 2760; 2850], ["XX"; "XX"; "XX"; "XX"; "XX"], ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            % A1-N1 and N1-A1 30 MHz; A1-B1 and B1-A1 20 MHz; A2 rows go with A2.
            testCase.lb = table(["A1"; "N1"; "A1"; "B1"; "A2"], ["N1"; "A1"; "B1"; "A1"; "N1"], [30; 30; 20; 20; 50], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            v = ["atc_family", "ATC"; "nexrad_family", "NEXRAD"; "single_freq_atc", "true"; "keep_rule", "lowest_in_band"
                "keep_band_mhz", "2700-2800"; "release_first", "true"; "move_all_atc", "false"; "add_nexrad_band_mhz", "2800-2900"
                "core_band_mhz", "2700-2800"; "waterfall", "true"; "waterfall_band_mhz", "2700-2900"; "atc_band_mhz", "2800-2900"
                "nexrad_band_mhz", "2800-3000"; "avoid_below_mhz", "2810"; "bonus_at_mhz", "2900"; "w_core", "1000000"
                "w_bonus", "1000"; "w_below", "1"; "hybrid", "false"; "w_core_hybrid", "1000000000"; "w_keep_hybrid", "200000"
                "step_order", "none"; "must_move_optional", "false"; "goal2", "guard_nex_top"; "nexrad_soft_top_mhz", "3000"
                "w2_atc_guard", "1000000000"; "w2_nexrad_above", "100000"; "w2_nexrad_mhz_above", "1"; "mode", "ordered"
                "seconds", "20"; "workers", "2"; "max_rounds", "50"];
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            writetable(table(v(:, 1), v(:, 2), VariableNames=["setting", "value"]), f);
            testCase.c = read_cpsat_settings_rev1([], f);
        end
    end

    methods (Static)
        function T = read_settings(f)
            % Every row as text, header on line 1 (readtable's own header
            % detection drops a first row whose value is text).
            io = detectImportOptions(f, Delimiter=",");
            io.VariableNamesLine = 1;
            io.DataLines = [2 Inf];
            io = setvartype(io, "string");
            T = readtable(f, io);
        end
    end

    methods (Test)
        function twoFreqAgenciesSettings(testCase)
            % Optional row two_freq_agencies (Nick, December 18, 2026: two
            % frequencies for the FAA radars only). By hand: absent or none
            % gives no agency; "FAA;AF" gives two prefixes in order.
            testCase.verifyEqual(testCase.c.two_freq_agencies, strings(0, 1));
            T = testCase.read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            g = fullfile(testCase.tmp, "agencies.csv");
            writetable([T; table("two_freq_agencies", "FAA;AF", VariableNames=["setting", "value"])], g);
            testCase.verifyEqual(read_cpsat_settings_rev1([], g).two_freq_agencies, ["FAA"; "AF"]);
            writetable([T; table("two_freq_agencies", "none", VariableNames=["setting", "value"])], g);
            testCase.verifyEqual(read_cpsat_settings_rev1([], g).two_freq_agencies, strings(0, 1));
        end

        function problemKeepsBothRecordsOfTheNamedAgency(testCase)
            % Single frequency for everyone but the named agency. Records:
            % FAA 1 (2710) and FAA 2 (2750) are one radar; AF 3 (2720) and
            % AF 4 (2760) are another; N1 is NEXRAD. By hand with
            % two_freq_agencies = FAA and release_first: AF 4 leaves (one
            % retired record), FAA 2 stays in the problem next to FAA 1, so
            % the record ids are FAA 1, FAA 2, AF 3, N1.
            gmf = table(["FAA 1"; "FAA 2"; "AF 3"; "AF 4"; "N1"], ["ATC"; "ATC"; "ATC"; "ATC"; "NEXRAD"], ...
                ["ASR-9"; "ASR-9"; "GPN-30"; "GPN-30"; "WSR-88D"], [1; 1; 2; 2; 3], ["L1"; "L1"; "L2"; "L2"; "L3"], ...
                [2710; 2750; 2720; 2760; 2760], repmat("XX", 5, 1), ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state"]);
            lb = table(["FAA 1"; "N1"; "AF 3"; "N1"], ["N1"; "FAA 1"; "N1"; "AF 3"], [30; 30; 20; 20], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            c2 = testCase.c; c2.two_freq_agencies = "FAA";
            [P, ~, info] = cpsat_problem_rev1([], gmf, lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyEqual(sort(P.radar_id), sort(["FAA 1"; "FAA 2"; "AF 3"; "N1"]));
            testCase.verifyEqual(info.n_retired, 1);
            c2.two_freq_agencies = strings(0, 1);
            [P0, ~, info0] = cpsat_problem_rev1([], gmf, lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyEqual(sort(P0.radar_id), sort(["FAA 1"; "AF 3"; "N1"]));
            testCase.verifyEqual(info0.n_retired, 2);
        end

        function problemKeepsTheLowerRecord(testCase)
            % Single frequency, lowest in 2700-2800, released first: A2
            % (2750) leaves with its rows; A1 (2710) moves in step 2. N1
            % moves in step 1; N2 (2850, in the added band) joins step 1.
            % B1 doesn't move by the phases. By hand: ids A1 B1 N1 N2,
            % steps 2 0 1 1, 4 rows left (A2-N1 goes).
            [P, E, info] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            testCase.verifyEqual(P.radar_id, ["A1"; "B1"; "N1"; "N2"]);
            testCase.verifyEqual(P.step, [2; 0; 1; 1]);
            testCase.verifyEqual(height(E), 4);
            testCase.verifyFalse(any(E.tx == "A2" | E.rx == "A2"));
            testCase.verifyEqual(info.n_retired, 1);
            testCase.verifyEqual(info.n_nex_added, 1);
        end

        function keepExistingHoldsTheUpperRecord(testCase)
            % keep_existing: a radar with a record at or above 2800 keeps
            % its highest such record in place. A2 refiled at 2850: A2 stays
            % (step 0), A1 retires. By hand: ids A2 B1 N1 N2, A2 step 0.
            g = testCase.gmf; g.gmf_freq_mhz(2) = 2850;
            c2 = testCase.c; c2.keep_rule = "keep_existing";
            [P, ~, info] = cpsat_problem_rev1([], g, testCase.lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyEqual(P.radar_id, ["A2"; "B1"; "N1"; "N2"]);
            testCase.verifyEqual(P.step(1), 0);
            testCase.verifyEqual(info.n_stay, 1);
        end

        function problemListsTheRadarsSerials(testCase)
            % Nick, December 17, 2026: "For the radars we are retuning, make
            % sure to add both gmf assignment numbers to the row for the
            % atc, even though we drop one assignment." By hand: A1 (2710)
            % and A2 (2750) are one radar; A2 retires. A1's row lists both
            % serials in frequency order and the released one with its
            % frequency; B1, N1, N2 list only themselves.
            [P, ~] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            testCase.verifyEqual(P.radar_serials, ["A1;A2"; "B1"; "N1"; "N2"]);
            testCase.verifyEqual(P.released_serials, ["A2"; ""; ""; ""]);
            testCase.verifyEqual(P.released_freq_mhz, ["2750"; ""; ""; ""]);
        end

        function mergedPartnersJoinTheRadarSerials(testCase)
            % Step 1 merged a channel pair (merged_serials, Nick December
            % 17, 2026, T1): A1's partner A1b was dropped in step 1. By
            % hand: A1's row lists A1, A1b, then A2 (the partner right
            % after its kept record), and A2 is released as before.
            g = testCase.gmf;
            g.merged_serials = ["A1b"; ""; ""; ""; ""];
            P = cpsat_problem_rev1([], g, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            testCase.verifyEqual(P.radar_serials(P.radar_id == "A1"), "A1;A1b;A2");
            testCase.verifyEqual(P.released_serials(P.radar_id == "A1"), "A2");
        end

        function keptUpperRecordListsTheLowerAsReleased(testCase)
            % keep_existing with A2 refiled at 2850: A2 stays, A1 (2710)
            % retires. By hand: A2's row lists "A1;A2" and releases A1 at
            % 2710 MHz.
            g = testCase.gmf; g.gmf_freq_mhz(2) = 2850;
            c2 = testCase.c; c2.keep_rule = "keep_existing";
            P = cpsat_problem_rev1([], g, testCase.lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyEqual(P.radar_serials(P.radar_id == "A2"), "A1;A2");
            testCase.verifyEqual(P.released_serials(P.radar_id == "A2"), "A1");
            testCase.verifyEqual(P.released_freq_mhz(P.radar_id == "A2"), "2710");
        end

        function retiredRecordStaysListedWithoutReleaseFirst(testCase)
            % release_first false: A2 stays in the problem, fixed. By
            % hand: both A1 and A2 rows list "A1;A2"; A1 releases A2, and
            % A2 (the retired record itself) releases nothing.
            c2 = testCase.c; c2.release_first = false;
            P = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyEqual(P.radar_serials(P.radar_id == "A2"), "A1;A2");
            testCase.verifyEqual(P.released_serials(P.radar_id == "A1"), "A2");
            testCase.verifyEqual(P.released_serials(P.radar_id == "A2"), "");
        end

        function recordsAddTheWaterfall(testCase)
            % Waterfall 2700-2900: B1 (2850) moves too, in the ATC step.
            % Core: A1 and N1 (today in 2700-2800). By hand: movers all 4;
            % w_move 1e6 for A1 and N1; bands ATC 2800-2900, NEXRAD
            % 2800-3000; second-goal guard weights on the ATC movers, B1
            % (2850) is not in the guard band so w2_stay 0.
            [P, ~] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, testCase.c);
            testCase.verifyEqual(m.mv, true(4, 1));
            testCase.verifyEqual(R.step, [2; 2; 1; 1]);
            testCase.verifyEqual(R.w_move, [1e6; 0; 1e6; 0]);
            testCase.verifyEqual([R.cand_lo_mhz R.cand_hi_mhz], [2800 2900; 2800 2900; 2800 3000; 2800 3000]);
            testCase.verifyEqual(R.w2_below, [1e9; 1e9; 0; 0]);
            testCase.verifyEqual(R.w2_stay, zeros(4, 1));
            testCase.verifyEqual(R.w_penalty, zeros(4, 1));
        end

        function radarCapUsesTheSmallestTodaySeparation(testCase)
            % gmf_cap = radar: a row's requirement is the smaller of the link
            % budget value and today's smallest separation between any
            % records of the two radars. A1-N1 needs 30; radar 1 has 2710
            % and 2750 today, N1 2760: smallest 10 MHz, so A1-N1 needs 10.
            % A1-B1 needs 20; today 2750 vs 2850 = 100, so 20 stays.
            c2 = testCase.c; c2.gmf_cap = "radar";
            [~, E, info] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c2, "n1", "n2");
            r = @(a, b) E.required_mhz(E.tx == a & E.rx == b);
            testCase.verifyEqual(r("A1", "N1"), 10);
            testCase.verifyEqual(r("N1", "A1"), 10);
            testCase.verifyEqual(r("A1", "B1"), 20);
            testCase.verifyEqual(info.n_radar_capped, 2);
        end

        function radarKeptCapSkipsTwoRetiredRecords(testCase)
            % Red team 2026-12-16 RT-01: gmf_cap = radar_kept takes today's
            % smallest separation only over record pairs with at least one
            % kept record. Radar A: A1 2710 (kept, lowest), A2 2750
            % (retired). Radar C: C1 2720 (kept), C2 2752 (retired).
            % A1-C1 needs 30. Today: A1-C1 10, A1-C2 42, A2-C1 30, A2-C2 2.
            % radar: min over all = 2. radar_kept: A2-C2 skipped, min 10.
            g = testCase.gmf([1 2], :);
            g = [g; table(["C1"; "C2"], ["ATC"; "ATC"], ["ASR-9"; "ASR-9"], [5; 5], ["L5"; "L5"], [2720; 2752], ["XX"; "XX"], ...
                VariableNames=g.Properties.VariableNames)];
            lb = table(["A1"; "C1"], ["C1"; "A1"], [30; 30], VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
            c2 = testCase.c; c2.gmf_cap = "radar";
            [~, E] = cpsat_problem_rev1([], g, lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyEqual(E.required_mhz(E.tx == "A1" & E.rx == "C1"), 2);
            c2.gmf_cap = "radar_kept";
            [~, E] = cpsat_problem_rev1([], g, lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyEqual(E.required_mhz(E.tx == "A1" & E.rx == "C1"), 10);
            testCase.verifyEqual(E.required_mhz(E.tx == "C1" & E.rx == "A1"), 10);
        end

        function edgesKeepTheLinkBudgetValue(testCase)
            % Red team RT-02: the rows keep the link budget's value and a
            % capped flag, so a capped row can be traced. A1-N1: 30 from the
            % link budget, 10 after the radar cap; A1-B1 20, not capped.
            c2 = testCase.c; c2.gmf_cap = "radar";
            [~, E] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c2, "n1", "n2");
            k = E.tx == "A1" & E.rx == "N1";
            testCase.verifyEqual(E.required_lb_mhz(k), 30);
            testCase.verifyEqual(E.radar_capped(k), true);
            k = E.tx == "A1" & E.rx == "B1";
            testCase.verifyEqual(E.required_lb_mhz(k), 20);
            testCase.verifyEqual(E.radar_capped(k), false);
        end

        function settingsTakeRadarKept(testCase)
            L = readlines(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"), EmptyLineRule="skip");
            f = fullfile(testCase.tmp, "kept.csv");
            writelines([L; "gmf_cap,radar_kept"], f);
            c2 = read_cpsat_settings_rev1([], f);
            testCase.verifyEqual(c2.gmf_cap, "radar_kept");
        end

        function recordCapIsTheDefault(testCase)
            % Without gmf_cap (settings files before it): rows unchanged.
            [~, E] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, testCase.c, "n1", "n2");
            testCase.verifyEqual(E.required_mhz(E.tx == "A1" & E.rx == "N1"), 30);
        end

        function badWeightsStop(testCase)
            c2 = testCase.c; c2.w_bonus = 0;     % w_below total can't stay under one bonus
            c2.goal2 = "none";
            [P, ~] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c2, "n1", "n2");
            testCase.verifyError(@() cpsat_records_rev1([], P, c2), "retune:cpsatRecords");
        end

        function baselineSeedSettings(testCase)
            % Optional rows baseline_workers and baseline_seed (Nick,
            % December 17, 2026, 22:19). Absent: NaN and -1 (the baseline
            % uses workers and no seed). Present: read as numbers; workers
            % must be a whole number at least 1 and the seed at least 0.
            testCase.verifyTrue(isnan(testCase.c.baseline_workers));
            testCase.verifyEqual(testCase.c.baseline_seed, -1);
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            T = test_cpsat_step3_rev1.read_settings(f);
            T2 = [T; table(["baseline_workers"; "baseline_seed"], ["1"; "11"], VariableNames=["setting", "value"])];
            g = fullfile(testCase.tmp, "seed.csv");
            writetable(T2, g);
            cs = read_cpsat_settings_rev1([], g);
            testCase.verifyEqual(cs.baseline_workers, 1);
            testCase.verifyEqual(cs.baseline_seed, 11);
            for bad = {["baseline_workers"; "0"], ["baseline_workers"; "1.5"], ["baseline_seed"; "-2"]}
                T3 = [T; table(bad{1}(1), bad{1}(2), VariableNames=["setting", "value"])];
                writetable(T3, g);
                testCase.verifyError(@() read_cpsat_settings_rev1([], g), "retune:cpsatSettings", strjoin(bad{1}, "="));
            end
        end

        function baselineRunIsSeededScenariosAreNot(testCase)
            % Only the pipeline's baseline step 3 (baseline=true) takes
            % baseline_workers and baseline_seed; a scenario run (default
            % baseline=false) keeps workers and no seed. By hand: the
            % status json records workers 1, seed 11 for the baseline and
            % workers 2, seed -1 otherwise.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            T = test_cpsat_step3_rev1.read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            T = [T; table(["baseline_workers"; "baseline_seed"], ["1"; "11"], VariableNames=["setting", "value"])];
            cf = fullfile(d, "cpsat_seed.csv");
            writetable(T, cf);
            args = {"lb_file", fullfile(d, "lb.csv"), "gmf_file", fullfile(d, "clean.csv"), ...
                "settings_file", fullfile(d, "ga.csv"), "cpsat_file", cf, "step1_phase", "n1", "step2_phase", "n2"};
            mkdir(fullfile(d, "b")); mkdir(fullfile(d, "s"));
            rb = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "b"), baseline=true);
            rs = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "s"));
            [~, ib] = fileparts(rb); [~, is] = fileparts(rs);
            Jb = jsondecode(fileread(fullfile(rb, "cpsat_status_" + ib + ".json")));
            Js = jsondecode(fileread(fullfile(rs, "cpsat_status_" + is + ".json")));
            testCase.verifyEqual([Jb.workers Jb.seed], [1 11]);
            testCase.verifyEqual([Js.workers Js.seed], [2 -1]);
            txt = readlines(fullfile(rb, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "solver: 1 worker, seed 11")), strjoin(txt, newline));
        end

        function baselineWorkLimitSettings(testCase)
            % Optional rows baseline_dtime and baseline_seconds (Nick,
            % December 18, 2026: "3", a work-based limit with a larger
            % budget for the seeded baseline). Absent: 0 (off) and NaN (the
            % baseline uses seconds). Present: both above 0.
            testCase.verifyEqual(testCase.c.baseline_dtime, 0);
            testCase.verifyTrue(isnan(testCase.c.baseline_seconds));
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            T = test_cpsat_step3_rev1.read_settings(f);
            T2 = [T; table(["baseline_dtime"; "baseline_seconds"], ["400"; "7200"], VariableNames=["setting", "value"])];
            g = fullfile(testCase.tmp, "dtime.csv");
            writetable(T2, g);
            cs = read_cpsat_settings_rev1([], g);
            testCase.verifyEqual(cs.baseline_dtime, 400);
            testCase.verifyEqual(cs.baseline_seconds, 7200);
            for bad = {["baseline_dtime"; "0"], ["baseline_dtime"; "x"], ["baseline_seconds"; "-1"]}
                T3 = [T; table(bad{1}(1), bad{1}(2), VariableNames=["setting", "value"])];
                writetable(T3, g);
                testCase.verifyError(@() read_cpsat_settings_rev1([], g), "retune:cpsatSettings", strjoin(bad{1}, "="));
            end
        end

        function mergedPartnersReadAsTextFromALongFile(testCase)
            % Red team 2026-12-18 RT-13: step 3 read the step 1 file with a
            % plain readtable, which guesses each column's type from the
            % first rows; in a real file the first merged partner sits
            % hundreds of rows down, so merged_serials read as numbers (all
            % NaN) and the partners never reached radar_serials. Here 700
            % filler records in another state come first (blank
            % merged_serials), then the 5 fixture records with A1 carrying
            % partner "A1P". By hand: the plan row of radar A1 lists A1, its
            % released record A2, and A1P.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            n = 700;
            filler = table("F" + (1:n)', repmat("NEXRAD", n, 1), repmat("WSR-88D", n, 1), (100 + (1:n))', ...
                "LF" + (1:n)', 2950 * ones(n, 1), repmat("ZZ", n, 1), strings(n, 1), ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz", "state", "merged_serials"]);
            g = testCase.gmf;
            g.merged_serials = ["A1P"; ""; ""; ""; ""];
            writetable([filler; g], fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            args = {"lb_file", fullfile(d, "lb.csv"), "gmf_file", fullfile(d, "clean.csv"), "states", "XX", ...
                "settings_file", fullfile(d, "ga.csv"), "cpsat_file", fullfile(d, "cpsat_settings_rev1.csv"), ...
                "step1_phase", "n1", "step2_phase", "n2"};
            mkdir(fullfile(d, "mp"));
            rd = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "mp"));
            [~, id] = fileparts(rd);
            P = readtable(fullfile(rd, "plan_" + id + ".csv"), TextType="string", Delimiter=",");
            row = P(strtrim(P.radar_id) == "A1", :);
            testCase.verifyEqual(height(row), 1);
            serials = strtrim(split(row.radar_serials, ";"));
            testCase.verifyTrue(all(ismember(["A1"; "A2"; "A1P"], serials)), row.radar_serials);
        end

        function baselineRunTakesTheWorkLimit(testCase)
            % Only the baseline run (baseline=true) takes baseline_dtime and
            % baseline_seconds. By hand: the baseline status json records
            % dtime 50 and wall_capped false, and the summary names the work
            % budget; the scenario run records dtime 0.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            T = test_cpsat_step3_rev1.read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            T = [T; table(["baseline_workers"; "baseline_seed"; "baseline_dtime"; "baseline_seconds"], ...
                ["1"; "11"; "50"; "300"], VariableNames=["setting", "value"])];
            cf = fullfile(d, "cpsat_dtime.csv");
            writetable(T, cf);
            args = {"lb_file", fullfile(d, "lb.csv"), "gmf_file", fullfile(d, "clean.csv"), ...
                "settings_file", fullfile(d, "ga.csv"), "cpsat_file", cf, "step1_phase", "n1", "step2_phase", "n2"};
            mkdir(fullfile(d, "bd")); mkdir(fullfile(d, "sd"));
            rb = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "bd"), baseline=true);
            rs = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "sd"));
            [~, ib] = fileparts(rb); [~, is] = fileparts(rs);
            Jb = jsondecode(fileread(fullfile(rb, "cpsat_status_" + ib + ".json")));
            Js = jsondecode(fileread(fullfile(rs, "cpsat_status_" + is + ".json")));
            testCase.verifyEqual(Jb.dtime, 50);
            testCase.verifyFalse(Jb.wall_capped);
            testCase.verifyEqual(Js.dtime, 0);
            txt = readlines(fullfile(rb, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "solver: 1 worker, seed 11, work limit 50 per level")), strjoin(txt, newline));
        end

        function calculatedSeparationSettings(testCase)
            % Optional rows separation (required, the default, or
            % calculated) and calculated_ceiling_mhz (needed with
            % calculated). By hand: absent -> "required", NaN; calculated
            % with 100 reads; calculated without a ceiling, a ceiling of 0,
            % or another word stops.
            testCase.verifyEqual(testCase.c.separation, "required");
            testCase.verifyTrue(isnan(testCase.c.calculated_ceiling_mhz));
            T = test_cpsat_step3_rev1.read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            g = fullfile(testCase.tmp, "calc.csv");
            writetable([T; table(["separation"; "calculated_ceiling_mhz"], ["calculated"; "100"], VariableNames=["setting", "value"])], g);
            cs = read_cpsat_settings_rev1([], g);
            testCase.verifyEqual(cs.separation, "calculated");
            testCase.verifyEqual(cs.calculated_ceiling_mhz, 100);
            for bad = {["separation"; "calculated"], ["separation"; "calculated"; "calculated_ceiling_mhz"; "0"], ["separation"; "smallest"]}
                b = reshape(bad{1}, 2, []).';
                writetable([T; table(b(:, 1), b(:, 2), VariableNames=["setting", "value"])], g);
                testCase.verifyError(@() read_cpsat_settings_rev1([], g), "retune:cpsatSettings", strjoin(bad{1}, "="));
            end
        end

        function calculatedRunReadsEvaluatedPairs(testCase)
            % separation = calculated: step 3 takes its rows from the link
            % budget's evaluated pairs file (lb_evaluated.csv beside
            % lb.csv), calculated separation at most the ceiling, no GMF
            % cap. A pair the link budget file doesn't have (N1->B1,
            % calculated 7 MHz, capped to 0 by the GMF) becomes a row; B1->N1
            % (calculated 0) doesn't; A1->B1 (calculated 150) is 100. With
            % gmf_cap radar the run stops. By hand: edges hold N1->B1 at 7,
            % no B1->N1, and nothing above 100.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            E = table(["A1"; "N1"; "A1"; "B1"; "A2"; "N1"; "B1"], ["N1"; "A1"; "B1"; "A1"; "N1"; "B1"; "N1"], ...
                [30; 30; 150; 20; 50; 7; 0], [30; 30; 20; 20; 50; 0; 0], ...
                VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz", "delta_f_required_mhz"]);
            writetable(E, fullfile(d, "lb_evaluated.csv"));
            T = test_cpsat_step3_rev1.read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            cf = fullfile(d, "cpsat_calc.csv");
            writetable([T; table(["separation"; "calculated_ceiling_mhz"], ["calculated"; "100"], VariableNames=["setting", "value"])], cf);
            args = {"lb_file", fullfile(d, "lb.csv"), "gmf_file", fullfile(d, "clean.csv"), ...
                "settings_file", fullfile(d, "ga.csv"), "cpsat_file", cf, "step1_phase", "n1", "step2_phase", "n2"};
            mkdir(fullfile(d, "cd"));
            rd = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "cd"));
            [~, id] = fileparts(rd);
            Ed = readtable(fullfile(rd, "edges_" + id + ".csv"), TextType="string");
            testCase.verifyTrue(any(Ed.tx == "N1" & Ed.rx == "B1" & Ed.required_mhz == 7), "N1->B1 at 7 MHz");
            testCase.verifyFalse(any(Ed.tx == "B1" & Ed.rx == "N1"), "no B1->N1 row");
            testCase.verifyLessThanOrEqual(max(Ed.required_mhz), 100);
            writetable([T; table(["separation"; "calculated_ceiling_mhz"; "gmf_cap"], ["calculated"; "100"; "radar"], ...
                VariableNames=["setting", "value"])], cf);
            mkdir(fullfile(d, "cd2"));
            testCase.verifyError(@() retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "cd2")), "retune:cpsatStep3");
        end

        function gmfCapFromSettings(testCase)
            % Optional row gmf_cap_from_mhz (Nick, December 18, 2026, 14:16:
            % "Calculated separation, but cap only the 100 MHz pairs at
            % today's separation"). By hand: absent -> NaN (cap every row);
            % 100 with gmf_cap radar reads 100; 0, -5, a word, or any value
            % with gmf_cap record stops.
            testCase.verifyTrue(isnan(testCase.c.gmf_cap_from_mhz));
            T = test_cpsat_step3_rev1.read_settings(fullfile(testCase.tmp, "cpsat_settings_rev1.csv"));
            g = fullfile(testCase.tmp, "from.csv");
            writetable([T; table(["gmf_cap"; "gmf_cap_from_mhz"], ["radar"; "100"], VariableNames=["setting", "value"])], g);
            cs = read_cpsat_settings_rev1([], g);
            testCase.verifyEqual(cs.gmf_cap_from_mhz, 100);
            % none (a scenario's way back to every row) reads NaN, also with gmf_cap record.
            writetable([T; table(["gmf_cap"; "gmf_cap_from_mhz"], ["record"; "none"], VariableNames=["setting", "value"])], g);
            testCase.verifyTrue(isnan(read_cpsat_settings_rev1([], g).gmf_cap_from_mhz));
            for bad = {["gmf_cap"; "radar"; "gmf_cap_from_mhz"; "0"], ["gmf_cap"; "radar"; "gmf_cap_from_mhz"; "-5"], ...
                    ["gmf_cap"; "radar"; "gmf_cap_from_mhz"; "high"], ["gmf_cap"; "record"; "gmf_cap_from_mhz"; "100"]}
                b = reshape(bad{1}, 2, []).';
                writetable([T; table(b(:, 1), b(:, 2), VariableNames=["setting", "value"])], g);
                testCase.verifyError(@() read_cpsat_settings_rev1([], g), "retune:cpsatSettings", strjoin(bad{1}, "="));
            end
        end

        function radarCapOnlyFromThreshold(testCase)
            % gmf_cap radar with gmf_cap_from_mhz: only rows needing at least
            % that much take today's radar separation. A1-N1 needs 30 and
            % today's smallest radar separation is 10. By hand: from 31 ->
            % A1-N1 stays 30, nothing capped; from 30 -> A1-N1 is 10, two
            % rows capped (both directions); A1-B1 (20) is 20 either way.
            c2 = testCase.c; c2.gmf_cap = "radar"; c2.gmf_cap_from_mhz = 31;
            [~, E, info] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c2, "n1", "n2");
            r = @(a, b) E.required_mhz(E.tx == a & E.rx == b);
            testCase.verifyEqual(r("A1", "N1"), 30);
            testCase.verifyEqual(info.n_radar_capped, 0);
            c2.gmf_cap_from_mhz = 30;
            [~, E, info] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c2, "n1", "n2");
            r = @(a, b) E.required_mhz(E.tx == a & E.rx == b);
            testCase.verifyEqual(r("A1", "N1"), 10);
            testCase.verifyEqual(r("N1", "A1"), 10);
            testCase.verifyEqual(r("A1", "B1"), 20);
            testCase.verifyEqual(info.n_radar_capped, 2);
        end

        function calculatedWithCapFromRuns(testCase)
            % separation calculated with gmf_cap radar and gmf_cap_from_mhz
            % 100 runs (the hybrid): A1->N1 (calculated 30, today 10 by
            % radar) stays 30 because 30 < 100; A1->B1 (calculated 150 ->
            % 100, today's radar separation 100) stays 100. By hand: edges
            % A1->N1 30, A1->B1 100.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            E = table(["A1"; "N1"; "A1"; "B1"; "A2"], ["N1"; "A1"; "B1"; "A1"; "N1"], [30; 30; 150; 20; 50], [30; 30; 20; 20; 50], ...
                VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz", "delta_f_required_mhz"]);
            writetable(E, fullfile(d, "lb_evaluated.csv"));
            T = test_cpsat_step3_rev1.read_settings(fullfile(d, "cpsat_settings_rev1.csv"));
            cf = fullfile(d, "cpsat_hybrid.csv");
            writetable([T; table(["separation"; "calculated_ceiling_mhz"; "gmf_cap"; "gmf_cap_from_mhz"], ["calculated"; "100"; "radar"; "100"], ...
                VariableNames=["setting", "value"])], cf);
            args = {"lb_file", fullfile(d, "lb.csv"), "gmf_file", fullfile(d, "clean.csv"), ...
                "settings_file", fullfile(d, "ga.csv"), "cpsat_file", cf, "step1_phase", "n1", "step2_phase", "n2"};
            mkdir(fullfile(d, "hy"));
            rd = retune_step3_cpsat_rev1([], args{:}, out_root=fullfile(d, "hy"));
            [~, id] = fileparts(rd);
            Ed = readtable(fullfile(rd, "edges_" + id + ".csv"), TextType="string");
            testCase.verifyEqual(Ed.required_mhz(Ed.tx == "A1" & Ed.rx == "N1"), 30);
            testCase.verifyEqual(Ed.required_mhz(Ed.tx == "A1" & Ed.rx == "B1"), 100);
        end

        function settingsAreRequired(testCase)
            f = fullfile(testCase.tmp, "bad.csv");
            writetable(table(["atc_family"; "mode"], ["ATC"; "fast"], VariableNames=["setting", "value"]), f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function oneSolveClearsTheCore(testCase)
            % End to end with CP-SAT (ordered): every core record (A1, N1)
            % clears, the plan passes the switch-order check, and the step
            % files the summary reads exist. By hand: a plan exists (A1 at
            % 2900, B1 at 2880 is 20 apart; N1 at 3000 is 100 from A1).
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
            core = plan.core == 1;
            testCase.verifyEqual(nnz(core), 2);
            testCase.verifyTrue(all(plan.new_freq_mhz(core) >= 2800));
            testCase.verifyTrue(isfile(fullfile(run_dir, "plan_" + run_id + "_step1.csv")));
            testCase.verifyTrue(isfile(fullfile(run_dir, "plan_" + run_id + "_step2.csv")));
            k = readtable(fullfile(run_dir, "kept_" + run_id + ".csv"), TextType="string");
            testCase.verifyEqual(height(k), 0);
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "core cleared: 2 of 2")));
            testCase.verifyTrue(any(contains(txt, "failing 0")));
            % Switch waves (Nick, December 17, 2026): every moving record
            % has a wave, the waves file and the rules file exist, and the
            % summary reports them with a passing wave check.
            testCase.verifyTrue(all(ismember(["switch_wave", "switch_cluster"], string(plan.Properties.VariableNames))));
            mvd = plan.new_freq_mhz ~= plan.current_freq_mhz & plan.released == 0;
            testCase.verifyTrue(all(plan.switch_wave(mvd) >= 1));
            testCase.verifyTrue(all(isnan(plan.switch_wave(~mvd))));
            testCase.verifyTrue(isfile(fullfile(run_dir, "waves_" + run_id + ".csv")));
            testCase.verifyTrue(isfile(fullfile(run_dir, "switch_rules_" + run_id + ".csv")));
            testCase.verifyTrue(any(contains(txt, "switch waves (mixed)")), strjoin(txt, newline));
            testCase.verifyTrue(any(contains(txt, "wave check: 0 failing")), strjoin(txt, newline));
            J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + run_id + ".json")));
            testCase.verifyEqual(J.switch_waves.waves, max(plan.switch_wave));
            % The plan row of a retuned ATC radar names both GMF records
            % (Nick, December 17, 2026, 20:16).
            testCase.verifyEqual(plan.radar_serials(plan.radar_id == "A1"), "A1;A2");
            testCase.verifyEqual(plan.released_serials(plan.radar_id == "A1"), "A2");
        end

        function wavePhaseOrderSetting(testCase)
            % Absent: false (mixed waves). true and false read; anything
            % else stops with retune:cpsatSettings.
            testCase.verifyFalse(testCase.c.switch_waves_phase_order);
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            L = readlines(f, EmptyLineRule="skip");
            writelines([L; "switch_waves_phase_order,true"], f);
            c = read_cpsat_settings_rev1([], f);
            testCase.verifyTrue(c.switch_waves_phase_order);
            writelines([L; "switch_waves_phase_order,maybe"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function nexradFixedSetting(testCase)
            % Absent: false. true and false read; anything else stops; true
            % with the two-stage baseline stops (it moves NEXRAD).
            testCase.verifyFalse(testCase.c.nexrad_fixed);
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            L = readlines(f, EmptyLineRule="skip");
            writelines([L; "nexrad_fixed,true"], f);
            testCase.verifyTrue(read_cpsat_settings_rev1([], f).nexrad_fixed);
            writelines([L; "nexrad_fixed,maybe"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
            nc = ["baseline,nexrad_clear_single_move"; "nc_clear_ref_mhz,2900"; "nc_nexrad_band_mhz,2800-3100"
                "nc_nexrad_soft_top_mhz,3020"; "nc_guard_thresholds_mhz,2810;2820"; "nc_floor_mhz,2900"
                "nc_keep_at_or_below_mhz,3000"; "nc_stage_b_mode,phased"];
            writelines([L; nc], f);
            read_cpsat_settings_rev1([], f);                       % the two-stage baseline alone reads
            writelines([L; nc; "nexrad_fixed,true"], f);
            try
                read_cpsat_settings_rev1([], f);
                testCase.verifyFail("nexrad_fixed with nexrad_clear_single_move should stop.");
            catch err
                testCase.verifyEqual(string(err.identifier), "retune:cpsatSettings");
                testCase.verifyTrue(contains(err.message, "nexrad_fixed"), err.message);
            end
        end

        function recordsHoldNexrad(testCase)
            % nexrad_fixed (Nick, December 21, 2026: "We keep the nexrad in
            % their current gmf frequency and then just retune the atc out
            % of 2700-2800mhz"). Records in order A1, B1, N1, N2 (as in
            % recordsAddTheWaterfall). By hand: movers A1 and B1 only; core
            % A1 only (N1 is in 2700-2800 MHz but holds), so w_move
            % [1e6 0 0 0]; no NEXRAD bonus or above-top weight; NEXRAD
            % step 0 (not moving).
            c2 = testCase.c; c2.nexrad_fixed = true;
            [P, ~] = cpsat_problem_rev1([], testCase.gmf, testCase.lb, testCase.ga, c2, "n1", "n2");
            [R, m] = cpsat_records_rev1([], P, c2);
            testCase.verifyEqual(m.mv, [true; true; false; false]);
            testCase.verifyEqual(m.core, [true; false; false; false]);
            testCase.verifyEqual(R.w_move, [1e6; 0; 0; 0]);
            testCase.verifyEqual(R.w_bonus, zeros(4, 1));
            testCase.verifyEqual(R.w2_above, zeros(4, 1));
            testCase.verifyEqual(R.step(3:4), [0; 0]);
        end

        function oneSolveHoldsNexrad(testCase)
            % End to end with NEXRAD held: N1 (2760) and N2 (2850) keep
            % their frequencies; A1 clears 2700-2800 MHz. Rows: A1-N1 30,
            % A1-N2 30 (both ways), A1-B1 20. By hand: A1 in 2800-2900 must
            % be at least 2790 (N1), outside 2821-2879 (N2), so 2800-2820 or
            % 2880-2900; B1 (2850) needs 20 from A1, which both ranges give.
            % A plan exists: core cleared 1 of 1, no kept core record.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            lb = [testCase.lb; table(["A1"; "N2"], ["N2"; "A1"], [30; 30], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"])];
            writetable(testCase.gmf, fullfile(d, "clean.csv"));
            writetable(lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            f = fullfile(d, "cpsat_settings_rev1.csv");
            writelines([readlines(f, EmptyLineRule="skip"); "nexrad_fixed,true"], f);
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", out_root=d);
            [~, run_id] = fileparts(run_dir);
            plan = readtable(fullfile(run_dir, "plan_" + run_id + ".csv"), TextType="string");
            nx = startsWith(plan.radar_id, "N");
            testCase.verifyEqual(plan.new_freq_mhz(nx), plan.current_freq_mhz(nx));
            a1 = plan.new_freq_mhz(plan.radar_id == "A1");
            testCase.verifyTrue((a1 >= 2800 && a1 <= 2820) || (a1 >= 2880 && a1 <= 2900), "A1 at " + a1);
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "core cleared: 1 of 1")), strjoin(txt, newline));
            testCase.verifyTrue(any(contains(txt, "failing 0")), strjoin(txt, newline));
        end

        function firstGoalSetting(testCase)
            % first_goal (Nick, December 22, 2026: urban areas first):
            % absent means off; on reads; anything else stops.
            testCase.verifyEqual(testCase.c.first_goal, "off");
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            L = readlines(f, EmptyLineRule="skip");
            writelines([L; "first_goal,on"], f);
            testCase.verifyEqual(read_cpsat_settings_rev1([], f).first_goal, "on");
            writelines([L; "first_goal,maybe"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function firstGoalGuards(testCase)
            % Red team 2026-12-22 RT-01, RT-02: the switch-first goal is
            % solved on the one standard solve with mixed waves. With the
            % two-stage baseline (margin rows solved in stage B) or with
            % switch_waves_phase_order true, a credited radar could land
            % after wave 1, so both stop.
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            L = readlines(f, EmptyLineRule="skip");
            L = L(~startsWith(L, "baseline,"));
            writelines([L; "first_goal,on"; "baseline,nexrad_clear_single_move"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
            writelines([L; "first_goal,on"; "switch_waves_phase_order,true"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
            writelines([L; "first_goal,on"; "switch_waves_phase_order,false"], f);
            testCase.verifyEqual(read_cpsat_settings_rev1([], f).first_goal, "on");
        end

        function familyMarginNeedsFixedNexrad(testCase)
            % margin_rank same_family_first reads on the one standard solve
            % only with nexrad_fixed true; pairs_first stays with the
            % two-stage baseline.
            f = fullfile(testCase.tmp, "cpsat_settings_rev1.csv");
            L = [readlines(f, EmptyLineRule="skip"); "margin_mhz,1"; "margin_case,strict"];
            writelines([L; "margin_rank,same_family_first"; "nexrad_fixed,true"], f);
            testCase.verifyEqual(read_cpsat_settings_rev1([], f).margin_rank, "same_family_first");
            writelines([L; "margin_rank,same_family_first"; "nexrad_fixed,false"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
            writelines([L; "margin_rank,same_family_first"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
            writelines([L; "margin_rank,pairs_first"; "nexrad_fixed,true"], f);
            testCase.verifyError(@() read_cpsat_settings_rev1([], f), "retune:cpsatSettings");
        end

        function familyMarginWithFixedNexrad(testCase)
            % NEXRAD held, margin by pair type, switch-first and flexibility
            % goals in one solve. Rows at 0 MHz in both directions that the
            % strict list flags: B1-N2 (both on 2850 MHz today), A1-B1, N1-N2.
            % By hand: margin levels 3 (ATC, A1-B1), 4 (N1-N2), 5 (B1-N2),
            % then 6 switch-first, 7 cross agency, 8 waves. N1 (2760) and N2
            % (2850) hold, 90 MHz apart, so N1-N2 is met. B1 moves off 2850
            % (B1-N2 met) and A1 ends 1 MHz or more from B1: 3 of 3 met.
            testCase.assumeTrue(has_ortools(), "no ortools");
            d = testCase.tmp;
            g = testCase.gmf;
            g.agency = repmat("FAA", height(g), 1);
            lb = testCase.lb(~(ismember(testCase.lb.tx_gmf_serial, ["A1", "B1"]) & ismember(testCase.lb.rx_gmf_serial, ["A1", "B1"])), :);
            writetable(g, fullfile(d, "clean.csv"));
            writetable(lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            writetable(table(["B1"; "N1"; "A1"], ["N2"; "N2"; "B1"], [5; 5; 5], ...
                VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]), fullfile(d, "strict.csv"));
            f = fullfile(d, "cpsat_settings_rev1.csv");
            writelines([readlines(f, EmptyLineRule="skip"); "nexrad_fixed,true"; "first_goal,on"; "flex_goals,cross_agency_then_waves"
                "margin_mhz,1"; "margin_case,strict"; "margin_rank,same_family_first"], f);
            gf = fullfile(d, "first_groups.csv");
            writetable(table("A1", "U1", 5, VariableNames=["record_id", "group", "weight"]), gf);
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", out_root=d, ...
                first_groups_file=gf, margin_eval_file=fullfile(d, "strict.csv"));
            [~, rid] = fileparts(run_dir);
            So = readtable(fullfile(run_dir, "work", "soft_rows.csv"), TextType="string");
            want = dictionary(["A1-B1", "N1-N2", "B1-N2"], [3 4 5]);
            testCase.verifyEqual(height(So), 3);
            testCase.verifyEqual(So.level, want(So.a + "-" + So.b));
            J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + rid + ".json")));
            testCase.verifyEqual([J.levels.level], [3 5 6 8]);    % 4 (two held NEXRAD) and 7 (one agency) are constants, so not solved
            testCase.verifyEqual([J.levels(1:3).objective], [1 1 5]);
            M = readtable(fullfile(run_dir, "margin_" + rid + ".csv"), TextType="string");
            testCase.verifyEqual(nnz(M.met == 1), 3);
            plan = readtable(fullfile(run_dir, "plan_" + rid + ".csv"), TextType="string");
            fr = @(r) plan.new_freq_mhz(plan.radar_id == r);
            testCase.verifyEqual([fr("N1") fr("N2")], [2760 2850]);
            testCase.verifyGreaterThanOrEqual(abs(fr("B1") - 2850), 1);
            testCase.verifyGreaterThanOrEqual(abs(fr("B1") - fr("A1")), 1);
        end

        function firstGoalFileChecks(testCase)
            % Red team 2026-12-22 RT-04, RT-05: a groups file with no rows
            % stops with a retune: error (not a MATLAB type error), and a
            % group record that is neither in the solve nor released by
            % drop-first stops (it would count as cleared without a check).
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            g = testCase.gmf;
            g.agency = repmat("FAA", height(g), 1);
            writetable(g, fullfile(d, "clean.csv"));
            writetable(testCase.lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            f = fullfile(d, "cpsat_settings_rev1.csv");
            writelines([readlines(f, EmptyLineRule="skip"); "nexrad_fixed,true"; "first_goal,on"], f);
            gf = fullfile(d, "first_groups.csv");
            run = @() retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", out_root=d, ...
                first_groups_file=gf);
            writelines("record_id,group,weight", gf);                    % header only
            testCase.verifyError(run, "retune:cpsatStep3");
            writetable(table(["A1"; "Z9"], ["U1"; "U1"], [5; 5], VariableNames=["record_id", "group", "weight"]), gf);
            testCase.verifyError(run, "retune:cpsatStep3");               % Z9: not in the solve, not released
        end

        function firstGoalLevels(testCase)
            % With first_goal on and the flexibility goals: the switch-first
            % level comes first (k0), then cross-agency (k0 + 1), then waves
            % (k0 + 2). The groups file names A1 in group U1 (weight 5).
            % By hand: A1 can
            % clear N1 and N2 in 2800-2820 or 2880-2900 and has no rule to
            % wait on, so the level earns 5.
            pe = pyenv;
            [st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
            testCase.assumeEqual(st, 0, "no ortools");
            d = testCase.tmp;
            lb = [testCase.lb; table(["A1"; "N2"], ["N2"; "A1"], [30; 30], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"])];
            g = testCase.gmf;
            g.agency = repmat("FAA", height(g), 1);      % the flexibility goals need an agency
            writetable(g, fullfile(d, "clean.csv"));
            writetable(lb, fullfile(d, "lb.csv"));
            writetable(testCase.ga, fullfile(d, "ga.csv"));
            f = fullfile(d, "cpsat_settings_rev1.csv");
            writelines([readlines(f, EmptyLineRule="skip"); "nexrad_fixed,true"; "first_goal,on"; "flex_goals,cross_agency_then_waves"], f);
            gf = fullfile(d, "first_groups.csv");
            writetable(table("A1", "U1", 5, VariableNames=["record_id", "group", "weight"]), gf);
            % no groups file: stops
            testCase.verifyError(@() retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", out_root=d), "retune:cpsatStep3");
            run_dir = retune_step3_cpsat_rev1([], lb_file=fullfile(d, "lb.csv"), gmf_file=fullfile(d, "clean.csv"), ...
                settings_file=fullfile(d, "ga.csv"), cpsat_file=f, step1_phase="n1", step2_phase="n2", out_root=d, ...
                first_groups_file=gf);
            [~, run_id] = fileparts(run_dir);
            R = readtable(fullfile(run_dir, "records_" + run_id + ".csv"), TextType="string", Delimiter=",");
            v = string(R.Properties.VariableNames);
            kf = str2double(extractBetween(v(endsWith(v, "_first_groups")), "L", "_first_groups"));
            testCase.verifySize(kf, [1 1]);
            testCase.verifyTrue(any(v == "L" + (kf + 1) + "_w_cross") && any(v == "L" + (kf + 2) + "_w_waves"), strjoin(v, ","));
            g = R.("L" + kf + "_first_groups");
            testCase.verifyEqual(g(R.record_id == "A1"), "U1");
            J = jsondecode(fileread(fullfile(run_dir, "cpsat_status_" + run_id + ".json")));
            L = J.levels; if iscell(L), L = [L{:}]; end
            testCase.verifyEqual(L([L.level] == kf).objective, 5);
            txt = readlines(fullfile(run_dir, "run_summary.txt"));
            testCase.verifyTrue(any(contains(txt, "switch-first goal")), strjoin(txt, newline));
            testCase.verifyTrue(any(contains(txt, "0 records left out")), strjoin(txt, newline));
            % the credited record switches in wave 1 (red team 2026-12-22: no test checked the plan)
            Pn = readtable(fullfile(run_dir, "plan_" + run_id + ".csv"), TextType="string", Delimiter=",");
            testCase.verifyEqual(Pn.switch_wave(Pn.radar_id == "A1"), 1);
        end
    end
end

function tf = has_ortools()
pe = pyenv;
[st, ~] = system(sprintf('"%s" -c "import ortools"', pe.Executable));
tf = st == 0;
end
