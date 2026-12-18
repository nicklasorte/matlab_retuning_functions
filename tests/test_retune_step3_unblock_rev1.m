classdef test_retune_step3_unblock_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP3_UNBLOCK_REV1 What would free each stuck radar, from
    %   made-up CSV files (the laydown of test_unblock_report_rev1, plus one
    %   record in another state that the state filter must drop):
    %
    %     A  ATC T1, state AA, 2700 MHz: mover into 2800-2840 MHz
    %     S  ATC T1, state AA, 2710 MHz: mover into 2800-2840 MHz; needs
    %        60 MHz from B
    %     B  NEX N1, state AA, 2850 MHz: fixed in phase p1; its family may
    %        move into p2's band, 2900-2950 MHz
    %     X  NEX N1, state ZZ, 2820 MHz: needs 100 MHz from S, but out of
    %        scope
    %
    %   By hand: S needs c <= 2790 MHz and has 2800-2840 MHz, so it's stuck,
    %   10 MHz short at 2800 MHz with B binding. B moving to 2900 MHz frees
    %   it (2800 MHz is then 100 MHz away). Band 2700-2760 MHz frees it (at
    %   least 90 MHz from B); band 2830-2840 MHz doesn't (at most 20 MHz).

    properties
        tmp
        gmf
        lb
        settings
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (TestMethodSetup)
        function write_inputs(testCase)
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.gmf = fullfile(testCase.tmp, "gmf.csv");
            writelines(["gmf_serial,family,radar_type,site_id,location_key,gmf_freq_mhz,state"
                "A,ATC,T1,1,L1,2700,AA"
                "S,ATC,T1,2,L2,2710,AA"
                "B,NEX,N1,3,L3,2850,AA"
                "X,NEX,N1,4,L4,2820,ZZ"], testCase.gmf);
            testCase.lb = fullfile(testCase.tmp, "lb.csv");
            writelines(["tx_gmf_serial,rx_gmf_serial,delta_f_required_mhz"
                "S,B,60"
                "S,X,100"
                "X,S,100"], testCase.lb);
            testCase.settings = testCase.write_settings(strings(0, 2));
        end
    end

    methods
        function f = write_settings(testCase, extra)
            s = ["setting", "value"
                "p1_move_family", "ATC"; "p1_from_lo_mhz", "2700"; "p1_from_hi_mhz", "2800"
                "p1_to_lo_mhz", "2800"; "p1_to_hi_mhz", "2840"; "p1_search_order", "high_first"
                "p1_optional_from_hi_mhz", "2800"; "p1_avoid_below_mhz", "2800"
                "p2_move_family", "NEX"; "p2_from_lo_mhz", "2800"; "p2_from_hi_mhz", "2900"
                "p2_to_lo_mhz", "2900"; "p2_to_hi_mhz", "2950"; "p2_search_order", "low_first"
                "p2_optional_from_hi_mhz", "2900"; "p2_avoid_below_mhz", "2900"
                "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
                "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"
                extra];
            f = fullfile(testCase.tmp, "ga_settings_" + string(matlab.lang.internal.uuid()) + ".csv");
            writelines(s(:, 1) + "," + s(:, 2), f);
        end

        function d = run_unblock(testCase, varargin)
            args = [{"lb_file", testCase.lb, "gmf_file", testCase.gmf, "states", "AA", ...
                "settings_file", testCase.settings, "phase", "p1", "blocker_families", "NEX", "blocker_phases", "p2", ...
                "whatif_bands_mhz", {(2700:2760)'; (2830:2840)'}, "out_root", testCase.tmp}, varargin];
            d = retune_step3_unblock_rev1([], args{:});
        end
    end

    methods (Test)
        function reportOnTheStuckRadar(testCase)
            d = testCase.run_unblock();
            [~, run_id] = fileparts(d);
            testCase.verifyTrue(endsWith(run_id, "_p1_AA_unblock"));                  % phase and states tag
            T = readtable(fullfile(d, "unblock_" + run_id + ".csv"), TextType="string");
            ex = readtable(fullfile(d, "exempt_" + run_id + ".csv"), TextType="string");
            testCase.verifyEqual(string(ex.radar_id), "S");                            % only S is stuck (X is out of scope)
            sh = T(T.lever == "shortfall", :);
            testCase.verifyEqual(sh.shortfall_mhz, 10);                               % |2800 - 2850| - 60
            testCase.verifyEqual(sh.binding_radar_id, "B");
            bm = T(T.lever == "blocker_moves", :);
            testCase.verifyEqual(bm.detail, "B");
            testCase.verifyEqual(bm.frees, 1);
            testCase.verifyEqual(bm.blocker_type, "N1");                              % added columns
            testCase.verifyEqual(bm.blocker_freq_mhz, 2850);
            b = T(T.lever == "band", :);
            testCase.verifyEqual(b.detail, ["2700-2760"; "2830-2840"]);
            testCase.verifyEqual(b.frees, [1; 0]);
            testCase.verifyTrue(all(ismissing(T.blocker_type(T.lever ~= "blocker_moves")) | T.blocker_type(T.lever ~= "blocker_moves") == ""));
            s = readlines(fullfile(d, "run_summary.txt"), EmptyLineRule="skip");
            testCase.verifyTrue(any(s == "stuck radars: 1 (1 records); report rows: 4"));   % 1 shortfall + 1 blocker + 2 bands
            testCase.verifyTrue(any(s == "levers that free a radar: 2"));
            testCase.verifyTrue(any(contains(s, "family band (NEX 2900-2950 MHz)")));
            testCase.verifyTrue(any(contains(s, "link budget: " + testCase.lb)));      % lb_label defaults to the file
        end

        function outOfScopeRecordWouldBlock(testCase)
            % With state ZZ in scope too, X (2820 MHz) also binds S: moving
            % B alone no longer frees it.
            d = testCase.run_unblock(states=["AA", "ZZ"]);
            [~, run_id] = fileparts(d);
            T = readtable(fullfile(d, "unblock_" + run_id + ".csv"), TextType="string");
            bm = T(T.lever == "blocker_moves" & T.detail == "B", :);
            testCase.verifyEqual(bm.frees, 0);
        end

        function inputErrors(testCase)
            % One phase per blocker family.
            testCase.verifyError(@() testCase.run_unblock(blocker_phases=["p2"; "p2"]), "retune:runInputs");
            % A blocker phase with no band in the settings.
            testCase.verifyError(@() testCase.run_unblock(blocker_phases="p9"), "retune:runInputs");
            % A phase that runs after another needs the earlier plan.
            testCase.settings = testCase.write_settings(["p1_after", "p0"]);
            testCase.verifyError(@() testCase.run_unblock(), "retune:runInputs");
        end
    end
end
