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
            % pct once; mac_method by type pair when the file has it.
            g = step2_split_groups_rev1([], "mag", ["tx", "rx", "tx_type", "rx_type", "pct", "mag_dbi", "mac_method"]);
            testCase.verifyEqual([g.name], ["run", "type_pairs"]);
            g = step2_split_groups_rev1([], "mag", ["tx", "rx", "tx_type", "rx_type", "pct", "mag_dbi"]);
            testCase.verifyEqual([g.name], "run");
        end

        function unknownKind(testCase)
            testCase.verifyError(@() step2_split_groups_rev1([], "fdr", "tx"), "retune:splitGroups");
        end
    end
end
