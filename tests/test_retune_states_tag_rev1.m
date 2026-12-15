classdef test_retune_states_tag_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_STATES_TAG_REV1 Output names use a short tag for the
    %   state list: "lower48" for the 48 contiguous states and DC in any
    %   order, "all" when the list is every state in the records, and the
    %   joined codes otherwise. Expected values are worked out by hand.

    properties (Constant)
        L48 = ["AL","AZ","AR","CA","CO","CT","DE","DC","FL","GA","ID","IL","IN","IA", ...
            "KS","KY","LA","ME","MD","MA","MI","MN","MS","MO","MT","NE","NV","NH","NJ","NM","NY", ...
            "NC","ND","OH","OK","OR","PA","RI","SC","SD","TN","TX","UT","VT","VA","WA","WV","WI","WY"];
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function lower48InAnyOrder(testCase)
            % 49 codes (48 states and DC), reversed: still "lower48"
            testCase.verifyEqual(numel(testCase.L48), 49);
            testCase.verifyEqual(retune_states_tag_rev1(fliplr(testCase.L48)), "lower48");
        end

        function lower48MinusOneIsJoined(testCase)
            % Without WY it isn't the lower 48: the 48 codes joined, 96 characters
            s = testCase.L48(1:end-1);
            testCase.verifyEqual(retune_states_tag_rev1(s), strjoin(s, ""));
            testCase.verifyEqual(strlength(retune_states_tag_rev1(s)), 96);
        end

        function lower48PlusAlaskaIsJoined(testCase)
            s = [testCase.L48, "AK"];
            testCase.verifyEqual(retune_states_tag_rev1(s), strjoin(s, ""));
        end

        function fewStatesJoined(testCase)
            % CA and NV, in the order given: "CANV" (the names earlier runs used)
            testCase.verifyEqual(retune_states_tag_rev1(["CA", "NV"]), "CANV");
        end

        function everyRecordStateIsAll(testCase)
            % The list equals every state in the records: "all"
            rec = ["NV", "CA", "AK", "CA"];
            testCase.verifyEqual(retune_states_tag_rev1(["AK", "CA", "NV"], rec), "all");
            testCase.verifyEqual(retune_states_tag_rev1(["CA", "NV"], rec), "CANV");
        end
    end
end
