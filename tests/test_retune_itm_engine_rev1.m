classdef test_retune_itm_engine_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_ITM_ENGINE_REV1 The pipeline's tf_itm_dll flag (Nick,
    %   December 15, 2026): false keeps matlab_itm; true picks the SEADLib
    %   DLL with the USGS terrain in seadlib_dir, and a run that can't use it
    %   stops before step 1, not hours into path loss.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function defaultIsMatlabItm(testCase)
            e = retune_itm_engine_rev1([], false, "C:\USGS");
            testCase.verifyEqual(e.name, "matlab_itm");
            testCase.verifyFalse(e.tf_itm_dll);
        end

        function dllOffWindowsStops(testCase)
            testCase.assumeFalse(ispc, "On Windows the check looks for the DLL instead.");
            testCase.verifyError(@() retune_itm_engine_rev1([], true, "C:\USGS"), "retune:seadlib");
        end

        function dllNeedsTheFolderAndDll(testCase)
            % On Windows: a folder without SEADLib.dll stops the run.
            testCase.assumeTrue(ispc, "Only Windows runs the DLL.");
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.verifyError(@() retune_itm_engine_rev1([], true, string(f.Folder)), "retune:seadlib");
        end
    end
end
