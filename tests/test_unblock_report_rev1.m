classdef test_unblock_report_rev1 < matlab.unittest.TestCase
    %TEST_UNBLOCK_REPORT_REV1 What would free each stuck radar (Nick,
    %   December 14, 2026). Made-up laydown, frequencies in MHz:
    %
    %     A   mover, current 2700, candidates 2800:2840
    %     S   stuck radar (group 2), current 2710, candidates 2800:2840
    %     B   fixed at 2850; S needs 60 MHz from it
    %   S needs |c - 2850| >= 60, so c <= 2790: no candidate fits.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function [R, E] = laydown()
            c = (2800:2840)';
            R = table(["A"; "S"; "B"], [true; true; false], [2700; 2710; 2850], {c; c; 2850}, [1; 2; 3], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            E = table("S", "B", 60, VariableNames=["tx", "rx", "required_mhz"]);
        end

        function T = rows_for(T, lever)
            T = T(T.lever == lever, :);
        end
    end

    methods (Test)
        function shortfallSingle(testCase)
            % Best channel for S is 2800: |2800 - 2850| - 60 = -10, so
            % S is 10 MHz short, and B binds.
            [R, E] = test_unblock_report_rev1.laydown();
            T = unblock_report_rev1([], R, E, 2);
            s = test_unblock_report_rev1.rows_for(T, "shortfall");
            testCase.verifyEqual(s.shortfall_mhz, 10);
            testCase.verifyEqual(s.binding_radar_id, "B");
            testCase.verifyFalse(s.frees);
        end

        function shortfallPair(testCase)
            % Two-frequency stuck radar P (records P1, P2, group 7, pair
            % offset 30), fixed Q at 2860 needs 40 from each. Margin of a
            % record at c: |c - 2860| - 40. With x = 2800 (margin 20) the
            % best y is 2825: record margin |2825 - 2860| - 40 = -5 and
            % pair gap 25 - 30 = -5, so the best worst margin is -5:
            % 5 MHz short. (y = 2824: gap -6; y = 2826: margin -6.)
            c = (2800:2840)';
            R = table(["P1"; "P2"; "Q"], [true; true; false], [2700; 2730; 2860], {c; c; 2860}, [7; 7; 9], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            E = table(["P1"; "P2"; "P1"], ["Q"; "Q"; "P2"], [40; 40; 30], VariableNames=["tx", "rx", "required_mhz"]);
            T = unblock_report_rev1([], R, E, 7);
            s = test_unblock_report_rev1.rows_for(T, "shortfall");
            testCase.verifyEqual(s.shortfall_mhz, 5);
        end

        function bindingNamesTheRadarWhenARecordIsBlockedAlone(testCase)
            % Red team RT-06: record P1 (one candidate, 2800) is blocked
            % alone by fixed Q2 (2820, 30 MHz): margin |2800 - 2820| - 30 =
            % -10. P2 (2800:2840) has no fixed blocker. The first P2 channel
            % that reaches the best value, 2820, also makes the pair gap
            % |2800 - 2820| - 30 = -10: a tie. P1's own blocker binds whatever
            % P2 does, so the shortfall is 10 MHz and the binding radar is
            % Q2, not "pair offset".
            c = (2800:2840)';
            R = table(["P1"; "P2"; "Q2"], [true; true; false], [2700; 2730; 2820], {2800; c; 2820}, [7; 7; 9], ...
                VariableNames=["radar_id", "moving", "current_freq_mhz", "candidates_mhz", "radar_group"]);
            E = table(["P1"; "P1"], ["Q2"; "P2"], [30; 30], VariableNames=["tx", "rx", "required_mhz"]);
            T = unblock_report_rev1([], R, E, 7);
            s = test_unblock_report_rev1.rows_for(T, "shortfall");
            testCase.verifyEqual(s.shortfall_mhz, 10);
            testCase.verifyEqual(s.binding_radar_id, "Q2");
        end

        function blockerMoveFrees(testCase)
            % B may move to 2900:2950: S then fits (2800 is 100 MHz from
            % 2900), so the lever frees S, and A still gets a channel.
            [R, E] = test_unblock_report_rev1.laydown();
            alt = cell(height(R), 1);
            alt{R.radar_id == "B"} = (2900:2950)';
            T = unblock_report_rev1([], R, E, 2, blocker_candidates_mhz=alt);
            b = test_unblock_report_rev1.rows_for(T, "blocker_moves");
            testCase.verifyEqual(b.detail, "B");
            testCase.verifyEqual(b.status, "solved");
            testCase.verifyTrue(b.frees);
        end

        function blockerMoveNotEnough(testCase)
            % Add fixed C at 2845, also 60 MHz from S. Moving B alone or C
            % alone leaves the other blocking: neither lever frees S.
            [R, E] = test_unblock_report_rev1.laydown();
            R = [R; table("C", false, 2845, {2845}, 4, VariableNames=R.Properties.VariableNames)];
            E = [E; table("S", "C", 60, VariableNames=E.Properties.VariableNames)];
            alt = cell(height(R), 1);
            alt{R.radar_id == "B"} = (2900:2950)';
            alt{R.radar_id == "C"} = (2900:2950)';
            T = unblock_report_rev1([], R, E, 2, blocker_candidates_mhz=alt);
            b = test_unblock_report_rev1.rows_for(T, "blocker_moves");
            testCase.verifyEqual(sort(b.detail), ["B"; "C"]);
            testCase.verifyEqual(b.frees, [false; false]);
        end

        function blockerWithoutCandidatesSkipped(testCase)
            % No candidates given for B: no blocker_moves row.
            [R, E] = test_unblock_report_rev1.laydown();
            T = unblock_report_rev1([], R, E, 2);
            testCase.verifyEmpty(test_unblock_report_rev1.rows_for(T, "blocker_moves"));
        end

        function otherBandFrees(testCase)
            % S in 2700:2760 clears B by at least 90 MHz: frees. In
            % 2830:2840 it can't (at most 20 MHz from 2850): doesn't.
            [R, E] = test_unblock_report_rev1.laydown();
            T = unblock_report_rev1([], R, E, 2, bands_mhz={(2700:2760)'; (2830:2840)'});
            b = test_unblock_report_rev1.rows_for(T, "band");
            testCase.verifyEqual(b.detail, ["2700-2760"; "2830-2840"]);
            testCase.verifyEqual(b.frees, [true; false]);
        end

        function otherStuckRadarsStayFixed(testCase)
            % Two stuck groups, 2 and 5. Testing group 2 keeps group 5 at
            % its current frequency (T, 2845, 60 MHz from S): moving B no
            % longer frees S, since T still blocks it.
            [R, E] = test_unblock_report_rev1.laydown();
            R = [R; table("T", true, 2845, {(2800:2840)'}, 5, VariableNames=R.Properties.VariableNames)];
            E = [E; table("S", "T", 60, VariableNames=E.Properties.VariableNames)];
            alt = cell(height(R), 1);
            alt{R.radar_id == "B"} = (2900:2950)';
            T = unblock_report_rev1([], R, E, [2; 5], blocker_candidates_mhz=alt);
            b = T(T.lever == "blocker_moves" & T.radar_group == 2, :);
            testCase.verifyFalse(b.frees);
        end
    end
end
