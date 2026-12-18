classdef test_retune_step1_clean_gmf_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STEP1_CLEAN_GMF_REV1 Step 1 on a made-up GMF Excel file
    %   (retune_test_laydown_rev1: five records at three sites): the radar
    %   CSV, the sites CSV, and the site map; relabeled types; the step 1
    %   rules passed through.

    properties
        L
        tmp
    end

    methods (TestMethodSetup)
        function make_laydown(testCase)
            testCase.tmp = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.L = retune_test_laydown_rev1(testCase, testCase.tmp);
        end
    end

    methods
        function out = run_step1(testCase, run_id, varargin)
            L_ = testCase.L;
            args = [{"gmf_xlsx", L_.gmf_xlsx, "equip_map", L_.equip_map, "out_folder", fullfile(testCase.tmp, "step1"), ...
                "run_id", run_id, "exclusion_csv", L_.exclusion_csv, "shared_csv", L_.shared_csv}, varargin];
            out = retune_step1_clean_gmf_rev1([], struct(allowed_root=testCase.tmp), args{:});
        end
    end

    methods (Test)
        function writesRecordsSitesAndMap(testCase)
            out = testCase.run_step1("a");
            d = fullfile(testCase.tmp, "step1");
            % By hand: three files, in this order.
            testCase.verifyEqual(out, [fullfile(d, "clean_gmf_a.csv"); fullfile(d, "clean_gmf_sites_a.csv"); ...
                fullfile(d, "clean_gmf_sites_map_a.png")]);
            testCase.verifyTrue(all(isfile(out)));
            r = readtable(out(1), TextType="string", Delimiter=",");
            s = readtable(out(2), TextType="string", Delimiter=",");
            testCase.verifyEqual(height(r), 5);                                  % 5 records kept
            testCase.verifyEqual(height(s), 3);                                  % 3 sites
            [~, k] = sort(r.gmf_serial);    % "C   000105" sorts before "FAA ..."
            testCase.verifyEqual(r.radar_type(k), ["WSR-88D"; "ASR-9"; "ASR-9"; "ASR-11"; "ASR-11"]);
            testCase.verifyEqual(r.gmf_freq_mhz(k), [2765; 2705; 2715; 2750; 2760]);
            testCase.verifyEqual(r.ant_height_m(k), [30; 20; 20; 15; 15]);
            testCase.verifyEqual(r.family(k), ["NEXRAD"; "ATC"; "ATC"; "ATC"; "ATC"]);
        end

        function replacementRelabelsTheType(testCase)
            % ASR-9 modeled as ASR-11: the two ASR-9 records become ASR-11,
            % and gmf_radar_type keeps ASR-9.
            out = testCase.run_step1("b", replace_from="ASR-9", replace_to="ASR-11");
            r = readtable(out(1), TextType="string", Delimiter=",");
            k = ismember(r.gmf_serial, ["FAA 000101", "FAA 000102"]);
            testCase.verifyEqual(r.radar_type(k), ["ASR-11"; "ASR-11"]);
            testCase.verifyEqual(r.gmf_radar_type(k), ["ASR-9"; "ASR-9"]);
            testCase.verifyEqual(nnz(r.radar_type == "ASR-11"), 4);              % 2 relabeled + 2 already ASR-11
        end

        function heightOverrideAndBound(testCase)
            % The WSR-88D (30 m) is above a 25 m bound: step 1 stops. With
            % an override to 24 m it passes, and only that record changes.
            testCase.verifyError(@() testCase.run_step1("c", max_ant_height_m=25), "retune:antennaHeight");
            f = fullfile(testCase.tmp, "heights.csv");
            writelines(["gmf_serial,ant_height_m,reason,source"; "C   000105,24,made-up reason,made-up source"], f);
            out = testCase.run_step1("d", max_ant_height_m=25, height_override_csv=f);
            r = readtable(out(1), TextType="string", Delimiter=",");
            testCase.verifyEqual(r.ant_height_m(r.gmf_serial == "C   000105"), 24);   % from the list
            testCase.verifyEqual(sort(r.ant_height_m(r.gmf_serial ~= "C   000105")), [15; 15; 20; 20]);
        end

        function outputsMustBeUnderAllowedRoot(testCase)
            % env.allowed_root guards where GMF-derived files go.
            L_ = testCase.L;
            other = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.verifyError(@() retune_step1_clean_gmf_rev1([], struct(allowed_root=other), gmf_xlsx=L_.gmf_xlsx, ...
                equip_map=L_.equip_map, out_folder=fullfile(testCase.tmp, "step1"), run_id="e", ...
                exclusion_csv=L_.exclusion_csv, shared_csv=L_.shared_csv), "retune:outFolder");
        end
    end
end
