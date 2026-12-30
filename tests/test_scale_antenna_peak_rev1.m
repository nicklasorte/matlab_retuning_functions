classdef test_scale_antenna_peak_rev1 < matlab.unittest.TestCase
    %TEST_SCALE_ANTENNA_PEAK_REV1 Another peak gain, same main beam shape, same far sidelobes in dBi.
    %   Made-up antenna.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function farSidelobesKeepTheirDbi(testCase)
            % Peak 40 to 36 dBi. Floor -30 dB is +10 dBi before; after,
            % 36 - 26 = +10 dBi. Beamwidths and the taper don't change.
            a = struct("type", "rect", "g_max_dBi", 40, "az_bw_deg", 2, "az_sll_dB", -25, "csc2_floor_dB", -30, "floor_dB", -30);
            b = scale_antenna_peak_rev1(a, 36);
            testCase.verifyEqual(b.g_max_dBi, 36);
            testCase.verifyEqual([b.floor_dB, b.csc2_floor_dB], [-26 -26]);
            testCase.verifyEqual([b.az_bw_deg, b.az_sll_dB], [2 -25]);
        end

        function samePeakChangesNothing(testCase)
            a = struct("g_max_dBi", 40, "csc2_floor_dB", -30, "floor_dB", -30);
            testCase.verifyEqual(scale_antenna_peak_rev1(a, 40), a);
        end

        function errors(testCase)
            a = struct("g_max_dBi", 40, "csc2_floor_dB", -30, "floor_dB", -30);
            testCase.verifyError(@() scale_antenna_peak_rev1(a, 10), "retune:gainModel");              % the floor would reach the peak
            testCase.verifyError(@() scale_antenna_peak_rev1(struct("g_max_dBi", 40), 36), "retune:gainModel");   % no floor
            testCase.verifyError(@() split_gain_model_rev1("k1@"), "retune:gainModel");
            testCase.verifyError(@() split_gain_model_rev1("k1@x"), "retune:gainModel");
            testCase.verifyError(@() split_gain_model_rev1("nexrad@40"), "retune:gainModel");          % its patterns have their own peak
        end

        function splitsTheModel(testCase)
            [key, peak] = split_gain_model_rev1("k1@31.5");
            testCase.verifyEqual(key, "k1");
            testCase.verifyEqual(peak, 31.5);
            [key, peak] = split_gain_model_rev1("k1");
            testCase.verifyEqual(key, "k1");
            testCase.verifyTrue(isnan(peak));
        end
    end
end
