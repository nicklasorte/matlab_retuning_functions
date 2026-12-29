classdef test_read_radar_table_rev1 < matlab.unittest.TestCase
    %TEST_READ_RADAR_TABLE_REV1 Groups of radars that never operate at the same time survive the read.
    %   Made-up records.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function a_rare_group_is_read(testCase)
            % 800 records; only the last two have a group.
            f = fullfile(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder, "r.csv");
            n = 800;
            g = strings(n, 1); g(end-1:end) = "ATC|XX|BASE";
            T = table("AA  " + (1:n)', 2700 + (1:n)'/10, g, VariableNames=["gmf_serial", "gmf_freq_mhz", "not_simultaneous_group"]);
            writetable(T, f);
            R = read_radar_table_rev1([], string(f));
            testCase.verifyEqual(R.not_simultaneous_group, g);
            testCase.verifyEqual(R.gmf_serial, T.gmf_serial);           % two spaces stay
            testCase.verifyEqual(R.gmf_freq_mhz, T.gmf_freq_mhz, AbsTol=1e-9);
        end

        function no_group_is_blank_text(testCase)
            f = fullfile(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder, "r.csv");
            writetable(table(["A"; "B"], ["" ; ""], VariableNames=["gmf_serial", "not_simultaneous_group"]), f);
            R = read_radar_table_rev1([], string(f));
            testCase.verifyEqual(R.not_simultaneous_group, ["" ; ""]);
        end
    end
end
