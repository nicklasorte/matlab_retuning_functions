classdef test_load_ga_phase_inputs_rev1 < matlab.unittest.TestCase
    %TEST_LOAD_GA_PHASE_INPUTS_REV1 Radar and edge tables for one phase.
    %   Made-up records, families, and bands:
    %     S1  fam A  type A1  site 1, L1, 150 MHz  } one radar (same site,
    %     S2  fam A  type A1  site 1, L1, 250 MHz  } type, and location)
    %     S3  fam A  type A2  site 2, L2, 230 MHz
    %     S4  fam B  type B1  site 3, L3, 145 MHz
    %     S5  fam A  type A3  site 4, L4, 120 MHz
    %     S6  fam A  type A2  site 1, L1, 260 MHz  (same site, other type: own radar)
    %   p1 moves family A in [100, 200) MHz into 200-300 MHz, whole radar:
    %   S1 moves, so S2 moves too; S5 moves. Candidates 200:1:300 (101).
    %   p2 moves family B in [100, 200) into 300-400 MHz, after p1.

    properties
        gmf
        lb
        settings
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            s = ["p1_move_family", "A"; "p1_from_lo_mhz", "100"; "p1_from_hi_mhz", "200"; "p1_to_lo_mhz", "200"; "p1_to_hi_mhz", "300"
                "p2_move_family", "B"; "p2_from_lo_mhz", "100"; "p2_from_hi_mhz", "200"; "p2_to_lo_mhz", "300"; "p2_to_hi_mhz", "400"
                "p2_after", "p1"; "p1_search_order", "high_first"; "p2_search_order", "low_first"; "p1_optional_from_hi_mhz", "200"; "p2_optional_from_hi_mhz", "200"; "p1_avoid_below_mhz", "200"; "p2_avoid_below_mhz", "300"; "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
            testCase.settings = table(s(:, 1), s(:, 2), VariableNames=["setting", "value"]);
            testCase.gmf = table(["S1"; "S2"; "S3"; "S4"; "S5"; "S6"], ["A"; "A"; "A"; "B"; "A"; "A"], ...
                ["A1"; "A1"; "A2"; "B1"; "A3"; "A2"], [1; 1; 2; 3; 4; 1], ...
                ["L1"; "L1"; "L2"; "L3"; "L4"; "L1"], [150; 250; 230; 145; 120; 260], ...
                VariableNames=["gmf_serial", "family", "radar_type", "site_id", "location_key", "gmf_freq_mhz"]);
            testCase.lb = table(["S1"; "S1"; "S4"; "S5"], ["S2"; "S3"; "S5"; "S2"], [30; 20; 40; 15], ...
                VariableNames=["tx_gmf_serial", "rx_gmf_serial", "delta_f_required_mhz"]);
        end
    end

    methods (Test)
        function firstPhaseMovesWholeRadars(testCase)
            [radars, edges, info] = load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, testCase.settings, "p1");
            testCase.verifyEqual(radars.radar_id, testCase.gmf.gmf_serial);
            testCase.verifyEqual(radars.moving, [true; true; false; false; true; false]);
            testCase.verifyEqual(radars.candidates_mhz{1}, (300:-1:200)');  % 101 candidates, high first (p1_search_order)
            testCase.verifyEqual(radars.candidates_mhz{3}, 230);            % fixed at its current frequency
            testCase.verifyEqual(radars.radar_group(1), radars.radar_group(2));
            testCase.verifyEqual(numel(unique(radars.radar_group)), 5);     % S1+S2, S3, S4, S5, S6
            testCase.verifyEqual(edges.required_mhz, [30; 20; 40; 15]);
            testCase.verifyEqual(info.n_moving, 3);
            testCase.verifyEqual(info.n_split_radars, 1);                   % S1/S2 straddles 200 MHz
            testCase.verifyEqual(info.after, "");
        end

        function searchOrderPicksTheEnd(testCase)
            % Nick, December 15, 2026: start the ATC at the top end and work
            % down. high_first lists candidates from to_hi down to to_lo;
            % low_first from to_lo up. p2 (family B, low_first) moves S4:
            % candidates 300:1:400 ascending.
            [r2, ~] = load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, testCase.settings, "p2");
            testCase.verifyEqual(r2.candidates_mhz{4}, (300:1:400)');
            [r1, ~] = load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, testCase.settings, "p1");
            testCase.verifyEqual(r1.candidates_mhz{1}(1), 300);
            testCase.verifyEqual(r1.candidates_mhz{1}(end), 200);
        end

        function searchOrderMustBeSetAndValid(testCase)
            % A study value: no default in public code. Missing or unknown
            % stops the run.
            s = testCase.settings;
            s.value(s.setting == "p1_search_order") = "sideways";
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, s, "p1"), "retune:gaLoader");
            s = testCase.settings(testCase.settings.setting ~= "p1_search_order", :);
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, s, "p1"), "retune:gaLoader");
        end

        function optionalMoversAndAvoidedChannels(testCase)
            % Nick, December 15, 2026: pull radars out of 2800-2810 MHz only if
            % that doesn't cost a radar its way out of 2700-2800 MHz. Here p1
            % gets an optional range 200-240 (S3 at 230 and S6 at 260: only S3
            % is in range, and S3's radar has no record below 200, so it is an
            % optional mover; S6 isn't). S1/S2 straddle 200: S1 is a core
            % mover, so the radar is core, not optional. avoid_below 210:
            % channels 200-209 go to the end of the list, high first:
            % 300, 299, ..., 210, then 209, ..., 200.
            s = testCase.settings;
            s.value(s.setting == "p1_optional_from_hi_mhz") = "240";
            s.value(s.setting == "p1_avoid_below_mhz") = "210";
            r = load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, s, "p1");
            testCase.verifyEqual(r.moving, [true; true; true; false; true; false]);
            testCase.verifyEqual(r.optional, [false; false; true; false; false; false]);
            testCase.verifyEqual(r.candidates_mhz{1}, [(300:-1:210)'; (209:-1:200)']);
        end

        function newSettingsAreRequired(testCase)
            for name = ["p1_optional_from_hi_mhz", "p1_avoid_below_mhz"]
                s = testCase.settings(testCase.settings.setting ~= name, :);
                testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, s, "p1"), "retune:gaLoader");
            end
            s = testCase.settings;
            s.value(s.setting == "p1_optional_from_hi_mhz") = "150";      % below from_hi
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, s, "p1"), "retune:gaLoader");
        end

        function recordOnlyWhenNotWholeRadar(testCase)
            s = testCase.settings;
            s.value(s.setting == "move_whole_radar") = "false";
            radars = load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, s, "p1");
            testCase.verifyEqual(radars.moving, [true; false; false; false; true; false]);   % S1 and S5 only
        end

        function laterPhaseWithEarlierPlan(testCase)
            % p2 moves S4 into 300-400 MHz; the p1 plan (S1 280, S2 290,
            % S5 210) becomes the current frequencies.
            plan = table(["S1"; "S2"; "S5"], [280; 290; 210], VariableNames=["gmf_serial", "freq_mhz"]);
            [radars, ~, info] = load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, testCase.settings, "p2", current_override=plan);
            testCase.verifyEqual(radars.moving, [false; false; false; true; false; false]);
            testCase.verifyEqual(radars.candidates_mhz{4}, (300:1:400)');
            testCase.verifyEqual(radars.current_freq_mhz, [280; 290; 230; 145; 210; 260]);
            testCase.verifyEqual(info.after, "p1");
        end

        function gaSettings(testCase)
            % pop 8, max pop 32, max_iter 100, no change 10; hole = source band;
            % watchdog = 3 x 100 generations.
            [~, ~, info] = load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, testCase.settings, "p1");
            g = info.ga_settings;
            testCase.verifyEqual([g.pop_size, g.max_pop_size, g.max_iter, g.max_num_no_change], [8 32 100 10]);
            testCase.verifyEqual(g.freq_hole_set, [100 200]);
            testCase.verifyEqual(info.max_generations, 300);
        end

        function badInputsFailLoudly(testCase)
            lb2 = testCase.lb;
            lb2.rx_gmf_serial(2) = "S9";                            % not in the GMF table
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, lb2, testCase.settings, "p1"), "retune:gaLoader");
            lb2 = testCase.lb;
            lb2.delta_f_required_mhz(3) = NaN;                       % unsolvable and not capped
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, lb2, testCase.settings, "p1"), "retune:gaLoader");
            lb2 = [testCase.lb; testCase.lb(1, :)];                  % same directed pair twice
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, lb2, testCase.settings, "p1"), "retune:gaLoader");
            g = testCase.gmf;
            g.gmf_serial(6) = "S1";                                  % serial not unique
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], g, testCase.lb, testCase.settings, "p1"), "retune:gaLoader");
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, testCase.settings, "p9"), "retune:gaLoader");
            plan = table("S9", 280, VariableNames=["gmf_serial", "freq_mhz"]);
            testCase.verifyError(@() load_ga_phase_inputs_rev1([], testCase.gmf, testCase.lb, testCase.settings, "p2", ...
                current_override=plan), "retune:gaLoader");
        end

        function settingsReaderKeepsEveryRowAsText(testCase)
            % A text value in the first row among numbers: readtable's header
            % guess dropped that row; the reader fixes header and data lines.
            f = string(tempname) + ".csv";
            c = onCleanup(@() delete(f));
            writelines(["setting,value,unit,source,verify_flag"; "p1_move_family,A,,s,"; "raster_mhz,1,MHz,s,"; "x,08081e4,,s,"], f);
            T = read_ga_settings_rev1([], f);
            testCase.verifyEqual(T.setting, ["p1_move_family"; "raster_mhz"; "x"]);
            testCase.verifyEqual(T.value, ["A"; "1"; "08081e4"]);
            writelines(["setting,value"; "a,1"; "a,2"], f);
            testCase.verifyError(@() read_ga_settings_rev1([], f), "retune:gaSettings");
        end
    end
end
