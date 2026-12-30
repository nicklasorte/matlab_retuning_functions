classdef test_relabel_radar_types_rev1 < matlab.unittest.TestCase
    %TEST_RELABEL_RADAR_TYPES_REV1 Scenario relabeling of step 1 records.
    %   Made-up records and types only.

    properties
        dir
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_files(testCase)
            testCase.dir = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            % Serial 007 and frequency 2705.50 must come back as written.
            writelines(["gmf_serial,radar_type,freq_mhz,family"; "007,OLD-A,2705.50,ATC"; ...
                "008,OLD-B,2710,ATC"; "009,KEEP,2800,WX"], fullfile(testCase.dir, "clean.csv"));
            writelines(["radar_type,family"; "OLD-A,ATC"; "OLD-B,ATC"; "KEEP,WX"; "NEW,ATC"], ...
                fullfile(testCase.dir, "map.csv"));
        end
    end

    methods (Test)
        function relabelsAndKeepsOriginal(testCase)
            f = fullfile(testCase.dir, "clean.csv");
            n = relabel_radar_types_rev1([], f, fullfile(testCase.dir, "map.csv"), ["OLD-A"; "OLD-B"], ["NEW"; "NEW"]);
            testCase.verifyEqual(n, 2);              % two records relabeled
            txt = readlines(f);
            testCase.verifyEqual(txt(1), "gmf_serial,radar_type,freq_mhz,family,gmf_radar_type");
            testCase.verifyEqual(txt(2), "007,NEW,2705.50,ATC,OLD-A");   % text kept exactly
            testCase.verifyEqual(txt(3), "008,NEW,2710,ATC,OLD-B");
            testCase.verifyEqual(txt(4), "009,KEEP,2800,WX,KEEP");
        end

        function oneVariantByEquipmentName(testCase)
            % Only the OLD-A records whose name has "(V)2" become NEW; an
            % OLD-B record with the same text stays.
            f = fullfile(testCase.dir, "named.csv");
            m = fullfile(testCase.dir, "map.csv");
            writelines(["gmf_serial,radar_type,equip_name"; "007,OLD-A,AN/OLD-A"; "008,OLD-A,AN/OLD-A(V)2"; ...
                "009,OLD-B,AN/OLD-B(V)2"], f);
            n = relabel_radar_types_rev1([], f, m, "OLD-A@(V)2", "NEW");
            testCase.verifyEqual(n, 1);
            txt = readlines(f);
            testCase.verifyEqual(txt(2:4), ["007,OLD-A,AN/OLD-A,OLD-A"; "008,NEW,AN/OLD-A(V)2,OLD-A"; "009,OLD-B,AN/OLD-B(V)2,OLD-B"]);
        end

        function variantErrors(testCase)
            f = fullfile(testCase.dir, "named.csv");
            m = fullfile(testCase.dir, "map.csv");
            writelines(["gmf_serial,radar_type,equip_name"; "007,OLD-A,AN/OLD-A"], f);
            go = @(from) relabel_radar_types_rev1([], f, m, from, repmat("NEW", numel(from), 1));
            testCase.verifyError(@() go("OLD-A@(V)9"), "retune:replaceTypes");             % matches no record
            testCase.verifyError(@() go("OLD-A@"), "retune:replaceTypes");                 % no text
            testCase.verifyError(@() go("TYPO@(V)2"), "retune:replaceTypes");              % type not mapped
            testCase.verifyError(@() go(["OLD-A"; "OLD-A@AN"]), "retune:replaceTypes");    % a record in two items
            testCase.verifyError(@() relabel_radar_types_rev1([], fullfile(testCase.dir, "clean.csv"), m, "OLD-A@AN", "NEW"), ...
                "retune:replaceTypes");                                                    % no equip_name column
        end

        function emptyListChangesNothing(testCase)
            f = fullfile(testCase.dir, "clean.csv");
            before = readlines(f);
            n = relabel_radar_types_rev1([], f, fullfile(testCase.dir, "map.csv"), strings(0, 1), strings(0, 1));
            testCase.verifyEqual(n, 0);
            testCase.verifyEqual(readlines(f), before);
        end

        function targetMustBeMapped(testCase)
            % The link budget loads only mapped types, so an unmapped target stops.
            testCase.verifyError(@() relabel_radar_types_rev1([], fullfile(testCase.dir, "clean.csv"), ...
                fullfile(testCase.dir, "map.csv"), "OLD-A", "MISSING"), "retune:replaceTypes");
        end

        function sourceMustBeMapped(testCase)
            testCase.verifyError(@() relabel_radar_types_rev1([], fullfile(testCase.dir, "clean.csv"), ...
                fullfile(testCase.dir, "map.csv"), "TYPO", "NEW"), "retune:replaceTypes");
        end

        function noChainedReplacement(testCase)
            % A type can't be both a source and a target (OLD-A -> OLD-B -> NEW).
            testCase.verifyError(@() relabel_radar_types_rev1([], fullfile(testCase.dir, "clean.csv"), ...
                fullfile(testCase.dir, "map.csv"), ["OLD-A"; "OLD-B"], ["OLD-B"; "NEW"]), "retune:replaceTypes");
        end

        function alreadyRelabeledStops(testCase)
            % Running twice on one file would lose the original type.
            f = fullfile(testCase.dir, "clean.csv");
            relabel_radar_types_rev1([], f, fullfile(testCase.dir, "map.csv"), "OLD-A", "NEW");
            testCase.verifyError(@() relabel_radar_types_rev1([], f, fullfile(testCase.dir, "map.csv"), "OLD-B", "NEW"), ...
                "retune:replaceTypes");
        end
    end
end
