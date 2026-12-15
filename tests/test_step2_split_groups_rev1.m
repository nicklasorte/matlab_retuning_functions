classdef test_step2_split_groups_rev1 < matlab.unittest.TestCase
    %TEST_STEP2_SPLIT_GROUPS_REV1 Which step 2 columns are listed once.
    %   Only columns the table has are used.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function pathlossGroups(testCase)
            % Hash once, records by tx and rx role, rpl_db by type pair.
            v = ["tx", "rx", "tx_serial", "rx_serial", "tx_type", "rx_type", "rpl_db", "pathloss_db", "screen_hash"];
            g = step2_split_groups_rev1([], "pathloss", v);
            testCase.verifyEqual([g.name], ["run", "records", "type_pairs"]);
            testCase.verifyEqual(g(2).roles, ["tx", "rx"]);
            testCase.verifyEqual(g(2).cols, ["serial", "type"]);
        end

        function pathlossWithoutHash(testCase)
            % An older file with no screen_hash: no run group.
            v = ["tx", "rx", "tx_serial", "rx_serial", "tx_type", "rx_type", "rpl_db", "pathloss_db"];
            g = step2_split_groups_rev1([], "pathloss", v);
            testCase.verifyEqual([g.name], ["records", "type_pairs"]);
        end

        function magGroups(testCase)
            % pct and mac_method by type pair: the coupling percentile is a
            % per-pair input, so it can differ between type pairs (a run
            % with two percentiles stopped with "Not constant within the
            % whole table: pct" when pct was a run constant).
            g = step2_split_groups_rev1([], "mag", ["tx", "rx", "tx_type", "rx_type", "pct", "mag_dbi", "mac_method"]);
            testCase.verifyEqual([g.name], "type_pairs");
            testCase.verifyEqual(g.cols, ["pct", "mac_method"]);
            g = step2_split_groups_rev1([], "mag", ["tx", "rx", "tx_type", "rx_type", "pct", "mag_dbi"]);
            testCase.verifyEqual([g.name], "type_pairs");
            testCase.verifyEqual(g.cols, "pct");
        end

        function magWithoutTypes(testCase)
            % No type columns: pct can only be listed once for the run.
            g = step2_split_groups_rev1([], "mag", ["tx", "rx", "pct", "mag_dbi"]);
            testCase.verifyEqual([g.name], "run");
        end

        function magPctPerPairRoundTrip(testCase)
            % Two type pairs at different percentiles write and read back
            % (write_split_csv_rev1 needs each group constant within its key).
            here = fileparts(mfilename("fullpath"));
            lb = fullfile(here, "..", "external", "matlab_retuning_linkbudget", "src");
            testCase.assumeTrue(isfolder(lb), "matlab_retuning_linkbudget not in external/");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(lb));
            d = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            t = table([1; 2; 3], [2; 3; 1], ["A"; "A"; "B"], ["A"; "B"; "A"], [99.99; 99; 99], [10; 12; 14], ...
                VariableNames=["tx", "rx", "tx_type", "rx_type", "pct", "mag_dbi"]);
            f = fullfile(d, "mag.csv");
            write_split_csv_rev1([], t, f, groups=step2_split_groups_rev1([], "mag", string(t.Properties.VariableNames)));
            back = read_split_csv_rev1([], f);
            back = sortrows(back(:, t.Properties.VariableNames), "tx");
            testCase.verifyEqual(back.pct, t.pct);
            testCase.verifyEqual(back.mag_dbi, t.mag_dbi);
        end

        function unknownKind(testCase)
            testCase.verifyError(@() step2_split_groups_rev1([], "fdr", "tx"), "retune:splitGroups");
        end
    end
end
