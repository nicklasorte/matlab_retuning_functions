classdef test_retune_pipeline_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_PIPELINE_REV1 The whole pipeline on the made-up laydown
    %   (retune_test_laydown_rev1: five records at three sites, every pair
    %   under 1 km, so step 2 reads no terrain), from a made-up GMF Excel
    %   file and a made-up inputs workbook. The dependency repos are the
    %   sibling clones, pinned at their own commits, so setup downloads
    %   nothing. Not covered: the compiled app (isdeployed), the CP-SAT
    %   engine, scenarios (2s), cases (2g), the optional link budget (2e),
    %   and the baseline (2f); each has its own tests.
    %
    %   Made-up phases: p1 moves the NEXRAD in 2700-2800 MHz into
    %   2900-3000 MHz; p2 moves the ATC in 2700-2800 MHz into 2800-2900 MHz.
    %   Every pair across sites needs the 40 MHz ceiling (unsolvable at
    %   0.5 km); the two records of an ASR need 10 MHz (pair offset). A plan
    %   exists by hand: ATC A 2890 and 2900, ATC B 2840 and 2850 (A to B at
    %   least 40 MHz), NEXRAD in 2940-3000 MHz.

    properties
        L
        work
        args
        out_a
        log_a
    end

    methods (TestClassSetup)
        function run_to_step2(testCase)
            testCase.work = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            old = path;
            testCase.addTeardown(@path, old);           % setup and the pipeline call addpath
            testCase.L = retune_test_laydown_rev1(testCase, fullfile(testCase.work, "in"));
            w = warning("off", "mag_pair:equalRates");
            testCase.addTeardown(@warning, w);
            testCase.write_workbook("inputs_stop2.xlsx", ["stop_after_step", "2"]);
            testCase.write_workbook("inputs_full.xlsx", ["stop_after_step", "3"]);
            testCase.write_workbook("inputs_cpsat.xlsx", ["step3_engine", "cpsat"]);
            L_ = testCase.L;
            % Dependency folders for setup: stand-ins in the temporary
            % folder, each with only a .git/HEAD at the sibling clone's
            % commit, so retune_setup_rev1 finds every repo at its pin and
            % never opens, moves, clones, or removes a real clone (the
            % code itself is on the path from retune_test_laydown_rev1).
            % Every folder this test writes is under testCase.work.
            ext = fullfile(testCase.work, "ext");
            d = fullfile(testCase.work, "in", "deps.csv");
            lines = "name,url,ref,paths,purpose";
            for k = 1:height(L_.deps)
                head = retune_head_commit_rev1(fullfile(L_.root, L_.deps.name(k)));
                testCase.fatalAssertEqual(extractBefore(head, 8), L_.deps.ref(k));
                g = fullfile(ext, L_.deps.name(k), ".git");
                mkdir(g);
                writelines(head, fullfile(g, "HEAD"));
                lines(end+1, 1) = L_.deps.name(k) + ",https://example.invalid/" + L_.deps.name(k) + ".git," + ...
                    L_.deps.ref(k) + ",.,made up"; %#ok<AGROW> five rows
            end
            writelines(lines, d);
            testCase.args = {"gmf_xlsx", L_.gmf_xlsx, "inputs_xlsx", fullfile(testCase.work, "in", "inputs_stop2.xlsx"), ...
                "rev", 1, "states", "all", "work_root", testCase.work, "deps_csv", d, "use_pool", false, ...
                "code_folder", ext, "cache_dir", fullfile(testCase.work, "cache")};
            test_retune_pipeline_rev1.assert_under(testCase, testCase.work, [ext, fullfile(testCase.work, "cache")]);
            a = testCase.args;
            [testCase.log_a, testCase.out_a] = evalc_pipeline(a);
        end
    end

    methods (Static)
        function assert_under(testCase, root, folders)
            % Guard: every folder the pipeline may create, move, or remove
            % is inside the test's temporary folder.
            root = string(root) + filesep;
            for f = string(folders)
                testCase.fatalAssertTrue(startsWith(f + filesep, root), f + " is outside " + root);
            end
        end
    end

    methods
        function write_workbook(testCase, name, extra)
            % Inputs workbook from CSV sheets (pack_csvs_to_workbook_rev1).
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
                extra];
            ga = ["setting", "value"
                "p1_move_family", "NEXRAD"; "p1_from_lo_mhz", "2700"; "p1_from_hi_mhz", "2800"
                "p1_to_lo_mhz", "2900"; "p1_to_hi_mhz", "3000"; "p1_search_order", "high_first"
                "p1_optional_from_hi_mhz", "2800"; "p1_avoid_below_mhz", "2900"
                "p2_move_family", "ATC"; "p2_from_lo_mhz", "2700"; "p2_from_hi_mhz", "2800"
                "p2_to_lo_mhz", "2800"; "p2_to_hi_mhz", "2900"; "p2_search_order", "high_first"
                "p2_optional_from_hi_mhz", "2800"; "p2_avoid_below_mhz", "2800"; "p2_after", "p1"
                "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
            f_ps = fullfile(in, "ps_" + name + ".csv");
            f_ga = fullfile(in, "ga.csv");
            writelines(ps(:, 1) + "," + ps(:, 2), f_ps);
            writelines(ga(:, 1) + "," + ga(:, 2), f_ga);
            cfg = fullfile(testCase.L.config_dir, ["radar_systems"; "tx_emission_masks"; "rx_selectivity"; "pair_inputs"; ...
                "run_settings"; "gmf_equipment_map"] + "_rev1.csv");
            pack_csvs_to_workbook_rev1([], [cfg; f_ga; f_ps; testCase.L.exclusion_csv; testCase.L.shared_csv], ["radar_systems"; "tx_emission_masks"; ...
                "rx_selectivity"; "pair_inputs"; "run_settings"; "gmf_equipment_map"; "ga_settings"; ...
                "pipeline_settings"; "gmf_exclusions"; "gmf_shared_locations"], fullfile(in, name));
        end

        function a = with(testCase, varargin)
            % The class arguments with some replaced.
            a = testCase.args;
            for k = 1:2:numel(varargin)
                i = find(strcmp(string(a(1:2:end)), varargin{k}));
                if isempty(i)
                    a = [a, varargin(k:k + 1)]; %#ok<AGROW> one or two options
                else
                    a{2*i} = varargin{k + 1};
                end
            end
            o = struct(a{:});
            test_retune_pipeline_rev1.assert_under(testCase, testCase.work, [o.work_root, o.code_folder, o.cache_dir]);
        end
    end

    methods (Test)
        function linkBudgetAfterStep2(testCase)
            out = testCase.out_a;
            rev = fullfile(testCase.work, "data", "rev1");
            testCase.verifyEqual(out.rev_dir, rev);
            testCase.verifyEqual(out.link_budget_csv, fullfile(rev, "step2", "link_budget_rev1_sync_cap40.csv"));   % states "all": no _partial
            testCase.verifyEqual(height(readtable(out.clean_csv, TextType="string")), 5);
            e = readtable(replace(out.link_budget_csv, ".csv", "_evaluated.csv"), TextType="string");
            testCase.verifyEqual(height(e), 20);                                           % 5 records: 20 directed pairs
            testCase.verifyEqual(sort(e.delta_f_required_mhz), [repmat(10, 4, 1); repmat(40, 16, 1)]);   % pair offset, ceiling
            testCase.verifyEqual(out.summary(1), "DRAFT//PRE-DECISIONAL");
            testCase.verifyTrue(contains(out.summary(2), "stopped after step 2"));
            for s = ["1_clean_gmf", "2a_pathloss", "2b_gain", "2c_sync_gain", "2d_link_budget"]
                testCase.verifyTrue(isfile(fullfile(rev, "stage_" + s + ".csv")), "no stage record for " + s);
            end
            testCase.verifyTrue(isfile(fullfile(rev, "stage_2a_pathloss_rev1.xlsx")));     % path loss stage workbook
            testCase.verifyFalse(isfile(fullfile(rev, "stage_3_plans.csv")));              % no step 3
        end

        function rerunSkipsEveryStage(testCase)
            lb = testCase.out_a.link_budget_csv;
            before = dir(lb).datenum;
            txt = evalc_pipeline(testCase.args);
            testCase.verifyEqual(count(txt, "inputs unchanged, skipped"), 5);    % 1, 2a, 2b, 2c, 2d
            testCase.verifyFalse(contains(txt, ": running"));
            testCase.verifyEqual(dir(lb).datenum, before);
        end

        function planFromStep3(testCase)
            % Same work folder, every step: stages 1 to 2d are reused (the
            % pipeline settings aren't in their hashes), and step 3 plans.
            a = testCase.with("inputs_xlsx", fullfile(testCase.work, "in", "inputs_full.xlsx"));
            [txt, out] = evalc_pipeline(a);
            testCase.verifyEqual(count(txt, "inputs unchanged, skipped"), 5);
            p1 = readtable(out.plan_step1_csv, TextType="string");
            p2 = readtable(out.plan_step2_csv, TextType="string");
            k = readtable(out.kept_csv, TextType="string");
            testCase.verifyEqual(height(k), 0);                                   % every record moves (plan exists by hand)
            nex = p1(p1.moved == 1, :);
            testCase.verifyEqual(string(nex.radar_id), "C   000105");             % step 1: the NEXRAD
            testCase.verifyTrue(nex.new_freq_mhz >= 2900 && nex.new_freq_mhz <= 3000);
            atc = p2(ismember(string(p2.radar_id), ["FAA 000101", "FAA 000102", "FAA 000103", "FAA 000104"]), :);
            testCase.verifyEqual(height(atc), 4);
            testCase.verifyTrue(all(atc.new_freq_mhz >= 2800 & atc.new_freq_mhz <= 2900));
            % Every link budget row holds on the final plan.
            f = containers.Map(cellstr(string(p2.radar_id)), num2cell(p2.new_freq_mhz));
            e = readtable(out.link_budget_csv, TextType="string");          % every pair has a row (all above 0 MHz)
            testCase.verifyEqual(height(e), 20);
            for r = 1:height(e)
                gap = abs(f(char(e.tx_gmf_serial(r))) - f(char(e.rx_gmf_serial(r))));
                testCase.verifyGreaterThanOrEqual(gap, e.delta_f_required_mhz(r), e.tx_gmf_serial(r) + " to " + e.rx_gmf_serial(r));
            end
            testCase.verifyTrue(isfile(out.histogram_png));
            s = readlines(fullfile(out.rev_dir, "pipeline_summary.txt"), EmptyLineRule="skip");
            testCase.verifyTrue(startsWith(s(3), "final plan: "));
            % Every pair across sites is unsolvable at 0.5 km and capped at
            % 40 MHz, so the plan passes the separation check and misses
            % the criterion at all three radars; the summary says both.
            testCase.verifyEqual(nnz(contains(s, "separation check step 2: all_pass true")), 1);
            testCase.verifyEqual(nnz(startsWith(s, "interference check")), 1);
            testCase.verifySubstring(s(startsWith(s, "interference check")), "NOT MET at 3 of 3 radars (6 of 6 radar pairs checked)");
            testCase.verifyTrue(isfile(out.interference_csv));
        end

        function inputErrors(testCase)
            % A GMF file that isn't there stops before setup.
            testCase.verifyError(@() evalc_pipeline(testCase.with("gmf_xlsx", "no_such_file.xlsx")), "retune:pipeline");
            % rev_dir must be inside work_root.
            other = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.verifyError(@() evalc_pipeline(testCase.with("rev_dir", other)), "retune:pipeline");
            % step3_engine cpsat needs a cpsat_settings sheet.
            testCase.verifyError(@() evalc_pipeline(testCase.with("inputs_xlsx", ...
                fullfile(testCase.work, "in", "inputs_cpsat.xlsx"), "rev", 2)), "retune:inputsWorkbook");
        end
    end
end

function [txt, out] = evalc_pipeline(a) %#ok<INUSD> a is used inside the evalc text
% Run the pipeline headless and return its printed lines and its output.
out = struct();
txt = evalc("out = retune_pipeline_rev1([], a{:});");
end
