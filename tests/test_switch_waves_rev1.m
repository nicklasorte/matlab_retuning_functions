classdef test_switch_waves_rev1 < matlab.unittest.TestCase
    %TEST_SWITCH_WAVES_REV1 Waves of radars that retune in any order, and their check.
    %   Made-up radars only. A radar must switch after another when its new
    %   frequency is within r of the other's current frequency (r = larger
    %   directed row; strictly less than r is a conflict). Every expected
    %   value is worked out by hand in the comment beside it.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "optimize")));
        end
    end

    methods (Static)
        function P = plan(ids, cur, new, opts)
            arguments
                ids (1, :) string
                cur (1, :) double
                new (1, :) double
                opts.group (1, :) string = ids
                opts.released (1, :) double = zeros(size(ids))
                opts.step (1, :) double = 2 * ones(size(ids))
                opts.agency (1, :) string = repmat("FAA", size(ids))
            end
            P = table(ids(:), opts.group(:), cur(:), new(:), opts.released(:), opts.step(:), opts.agency(:), ...
                VariableNames=["radar_id", "radar_group", "current_freq_mhz", "new_freq_mhz", "released", "step", "agency"]);
        end
        function E = rows(tx, rx, r)
            E = table(string(tx(:)), string(rx(:)), r(:), VariableNames=["tx", "rx", "required_mhz"]);
        end
        function [P, E] = diamond()
            % a: 100 -> 500 (NOAA); b: 200 -> 100; c: 300 -> 101; d: 900 -> 250.
            % Rows: a-b 10, a-c 10, b-d 60, c-d 60.
            % b's new 100 is 0 from a's current 100 (< 10): a before b.
            % c's new 101 is 1 from a's current 100 (< 10): a before c.
            % d's new 250 is 50 from b's current 200 (< 60): b before d;
            % 50 from c's current 300 (< 60): c before d.
            % Nothing else conflicts (a's new 500 is far from every current;
            % b's and c's new are 800 from d's current 900).
            P = test_switch_waves_rev1.plan(["a" "b" "c" "d"], [100 200 300 900], [500 100 101 250], ...
                agency=["NOAA" "FAA" "FAA" "FAA"]);
            E = test_switch_waves_rev1.rows(["a" "a" "b" "c"], ["b" "c" "d" "d"], [10 10 60 60]);
        end
    end

    methods (Test)
        function chainGivesOneWavePerLink(testCase)
            % a: 10 -> 20, b: 20 -> 30, c: 30 -> 40; rows a-b 5, b-c 5.
            % a's new 20 sits on b's current 20: b first. b's new 30 sits on
            % c's current 30: c first. Chain c -> b -> a: waves c 1, b 2, a 3.
            P = test_switch_waves_rev1.plan(["a" "b" "c"], [10 20 30], [20 30 40]);
            E = test_switch_waves_rev1.rows(["a" "b"], ["b" "c"], [5 5]);
            [W, S] = switch_waves_rev1([], P, E);
            testCase.verifyEqual(W.switch_wave, [3; 2; 1]);
            testCase.verifyEqual(S.waves, 3);
            testCase.verifyEqual(S.wave_sizes, [1 1 1]);
            testCase.verifyEqual(S.forced_pairs, 3);    % c<b, b<a, c<a
        end

        function farApartRadarsShareOneWave(testCase)
            % Three radars 100 MHz apart with 5 MHz rows: no conflict, 1 wave,
            % all 3 free (no rule at all), no clusters.
            P = test_switch_waves_rev1.plan(["a" "b" "c"], [100 200 300], [150 250 350]);
            E = test_switch_waves_rev1.rows(["a" "b"], ["b" "c"], [5 5]);
            [W, S] = switch_waves_rev1([], P, E);
            testCase.verifyEqual(W.switch_wave, [1; 1; 1]);
            testCase.verifyEqual([S.waves, S.free_radars, S.clusters, S.rules], [1 3 0 0]);
        end

        function diamondSharesTheMiddleWave(testCase)
            % Diamond a -> b, a -> c, b -> d, c -> d: waves a 1, b 2, c 2, d 3.
            % Forced pairs: a<b, a<c, a<d, b<d, c<d = 5. One cluster of 4.
            % Cross-agency rules: a (NOAA) -> b and a -> c (FAA) = 2.
            [P, E] = test_switch_waves_rev1.diamond();
            [W, S, rules] = switch_waves_rev1([], P, E);
            testCase.verifyEqual(W.switch_wave, [1; 2; 2; 3]);
            testCase.verifyEqual([S.waves, S.rules, S.forced_pairs, S.clusters, S.largest_cluster, S.cross_agency_rules], ...
                [3 4 5 1 4 2]);
            testCase.verifyEqual(numel(unique(W.switch_cluster)), 1);
            testCase.verifyEqual(height(rules), 4);
            testCase.verifyEqual(sort(rules.from_radar + ">" + rules.to_radar), ["a>b"; "a>c"; "b>d"; "c>d"]);
        end

        function phaseOrderPutsLowerStepsFirst(testCase)
            % x (step 1) and y (step 2) far apart. Mixed waves (default): both
            % wave 1. With phase_order: x wave 1, y wave 2.
            P = test_switch_waves_rev1.plan(["x" "y"], [100 500], [150 550], step=[1 2]);
            E = test_switch_waves_rev1.rows("x", "y", 5);
            W = switch_waves_rev1([], P, E);
            testCase.verifyEqual(W.switch_wave, [1; 1]);
            W = switch_waves_rev1([], P, E, phase_order=true);
            testCase.verifyEqual(W.switch_wave, [1; 2]);
        end

        function recordsOfOneRadarShareAWave(testCase)
            % Radar g: r1 10 -> 20, r2 50 -> 60. z: 20 -> 80. Row r1-z 5:
            % r1's new 20 on z's current 20: z first. Row r1-r2 100 is
            % inside one radar (they switch together): ignored. Waves z 1,
            % g 2 for both records.
            P = test_switch_waves_rev1.plan(["r1" "r2" "z"], [10 50 20], [20 60 80], group=["g" "g" "z"]);
            E = test_switch_waves_rev1.rows(["r1" "r1"], ["z" "r2"], [5 100]);
            W = switch_waves_rev1([], P, E);
            testCase.verifyEqual(W.switch_wave, [2; 2; 1]);
        end

        function exactlyRApartClears(testCase)
            % a 10 -> 50, b 45 -> 90. a's new 50 is 5 from b's current 45.
            % r 5: not less than 5, so no rule (1 wave). r 5.5: b first.
            P = test_switch_waves_rev1.plan(["a" "b"], [10 45], [50 90]);
            W = switch_waves_rev1([], P, test_switch_waves_rev1.rows("a", "b", 5));
            testCase.verifyEqual(W.switch_wave, [1; 1]);
            W = switch_waves_rev1([], P, test_switch_waves_rev1.rows("a", "b", 5.5));
            testCase.verifyEqual(W.switch_wave, [2; 1]);
        end

        function largerDirectedRowCounts(testCase)
            % a 10 -> 50, b 45 -> 90; rows a->b 2 and b->a 8: r = 8.
            % a's new 50 is 5 from b's current 45 (< 8): b first.
            P = test_switch_waves_rev1.plan(["a" "b"], [10 45], [50 90]);
            W = switch_waves_rev1([], P, test_switch_waves_rev1.rows(["a" "b"], ["b" "a"], [2 8]));
            testCase.verifyEqual(W.switch_wave, [2; 1]);
        end

        function stayingAndReleasedRadarsHaveNoWave(testCase)
            % s stays (20 -> 20), q is released; both would conflict with a
            % (10 -> 20, rows 5) if they moved. a: wave 1; s and q: NaN.
            P = test_switch_waves_rev1.plan(["a" "s" "q"], [10 20 20], [20 20 25], released=[0 0 1]);
            E = test_switch_waves_rev1.rows(["a" "a"], ["s" "q"], [5 5]);
            [W, S] = switch_waves_rev1([], P, E);
            testCase.verifyEqual(W.switch_wave, [1; NaN; NaN]);
            testCase.verifyEqual(S.radars_moving, 1);
        end

        function metMarginRowsAreRules(testCase)
            % a 10 -> 20, b 20 -> 40, no link budget row. Margin row a-b
            % 1 MHz, met: a's new 20 is 0 from b's current 20 (< 1): b first.
            % The same row not met: no rule.
            P = test_switch_waves_rev1.plan(["a" "b"], [10 20], [20 40]);
            E = test_switch_waves_rev1.rows(strings(0, 1), strings(0, 1), zeros(0, 1));
            M = table("a", "b", 1, 1, VariableNames=["a", "b", "soft_mhz", "met"]);
            [W, S, rules] = switch_waves_rev1([], P, E, margin=M);
            testCase.verifyEqual(W.switch_wave, [2; 1]);
            testCase.verifyEqual(rules.kind, "margin");
            testCase.verifyEqual(S.rules, 1);
            M.met = 0;
            W = switch_waves_rev1([], P, E, margin=M);
            testCase.verifyEqual(W.switch_wave, [1; 1]);
        end

        function cycleStops(testCase)
            % a 10 -> 20, b 20 -> 10, row 5: each new sits on the other's
            % current. No order works: retune:switchWaves.
            P = test_switch_waves_rev1.plan(["a" "b"], [10 20], [20 10]);
            testCase.verifyError(@() switch_waves_rev1([], P, test_switch_waves_rev1.rows("a", "b", 5)), ...
                "retune:switchWaves");
        end

        function rowsGivenAsAB(testCase)
            % The same chain as chainGivesOneWavePerLink, rows named a, b.
            P = test_switch_waves_rev1.plan(["a" "b" "c"], [10 20 30], [20 30 40]);
            E = table(["a"; "b"], ["b"; "c"], [5; 5], VariableNames=["a", "b", "required_mhz"]);
            W = switch_waves_rev1([], P, E);
            testCase.verifyEqual(W.switch_wave, [3; 2; 1]);
        end


        function nothingMovingOrNoRows(testCase)
            % Empty plan, plan with nothing moving, and no rows: no waves,
            % no rules; every moving radar in wave 1 when there are no rows.
            P = test_switch_waves_rev1.plan(strings(1, 0), zeros(1, 0), zeros(1, 0));
            E0 = test_switch_waves_rev1.rows(strings(0, 1), strings(0, 1), zeros(0, 1));
            [W, S] = switch_waves_rev1([], P, E0);
            testCase.verifyEqual(height(W), 0);
            testCase.verifyEqual([S.waves, S.rules, S.radars_moving], [0 0 0]);
            P = test_switch_waves_rev1.plan(["a" "b"], [10 20], [10 20]);
            [W, S] = switch_waves_rev1([], P, E0);
            testCase.verifyTrue(all(isnan(W.switch_wave)));
            testCase.verifyEqual(S.waves, 0);
            P = test_switch_waves_rev1.plan(["a" "b"], [10 20], [20 10]);
            [W, S] = switch_waves_rev1([], P, E0);
            testCase.verifyEqual(W.switch_wave, [1; 1]);
            testCase.verifyEqual(S.free_radars, 2);
        end

        function offGridFrequencies(testCase)
            % a 10 -> 50.5, b 45 -> 90, r 5.5: a's new 50.5 is 5.5 from b's
            % current 45, not less: no rule. r 5.6: b first.
            P = test_switch_waves_rev1.plan(["a" "b"], [10 45], [50.5 90]);
            W = switch_waves_rev1([], P, test_switch_waves_rev1.rows("a", "b", 5.5));
            testCase.verifyEqual(W.switch_wave, [1; 1]);
            W = switch_waves_rev1([], P, test_switch_waves_rev1.rows("a", "b", 5.6));
            testCase.verifyEqual(W.switch_wave, [2; 1]);
        end

        function phaseOrderStopsOnABackwardRule(testCase)
            % x (step 1) 10 -> 20, y (step 2) 20 -> 80, row 5: x's new sits
            % on y's current, so y must go first: a step-2 radar before a
            % step-1 radar. With phase_order: retune:switchWaves.
            P = test_switch_waves_rev1.plan(["x" "y"], [10 20], [20 80], step=[1 2]);
            testCase.verifyError(@() switch_waves_rev1([], P, test_switch_waves_rev1.rows("x", "y", 5), phase_order=true), ...
                "retune:switchWaves");
        end

        function checkCatchesMissingSplitAndOutOfPhaseWaves(testCase)
            % Red team 2026-12-17 RT-05. A moving record with a NaN wave, a
            % wave of 0, records of one radar in two waves, and (with
            % phase_order) a step-2 radar before a step-1 radar each fail.
            [P, E] = test_switch_waves_rev1.diamond();
            W = switch_waves_rev1([], P, E);
            Wn = W; Wn.switch_wave(4) = NaN;
            testCase.verifyGreaterThanOrEqual(check_switch_waves_rev1([], P, E, Wn).n_fail, 1);
            Wz = W; Wz.switch_wave(:) = Wz.switch_wave - 1;
            testCase.verifyGreaterThanOrEqual(check_switch_waves_rev1([], P, E, Wz).n_fail, 1);
            P2 = test_switch_waves_rev1.plan(["r1" "r2" "z"], [10 50 300], [20 60 400], group=["g" "g" "z"]);
            E2 = test_switch_waves_rev1.rows(strings(0, 1), strings(0, 1), zeros(0, 1));
            W2 = switch_waves_rev1([], P2, E2); W2.switch_wave(2) = 2;
            testCase.verifyEqual(check_switch_waves_rev1([], P2, E2, W2).n_fail, 1);
            P3 = test_switch_waves_rev1.plan(["x" "y"], [100 500], [150 550], step=[1 2]);
            E3 = test_switch_waves_rev1.rows("x", "y", 5);
            W3 = switch_waves_rev1([], P3, E3); W3.switch_wave = [2; 1];
            testCase.verifyEqual(check_switch_waves_rev1([], P3, E3, W3).n_fail, 0);
            testCase.verifyEqual(check_switch_waves_rev1([], P3, E3, W3, phase_order=true).n_fail, 1);
        end

        function checkPassesTheLayering(testCase)
            [P, E] = test_switch_waves_rev1.diamond();
            W = switch_waves_rev1([], P, E);
            C = check_switch_waves_rev1([], P, E, W);
            testCase.verifyTrue(C.all_pass);
            testCase.verifyEqual(C.n_fail, 0);
        end

        function checkCatchesBadWaves(testCase)
            % d moved into wave 2 with b and c: d's new 250 is 50 from b's
            % current 200 and from c's current 300 (< 60) inside one wave:
            % 2 failures (b, d) and (c, d). b moved into
            % wave 1 with a: b's new 100 sits on a's current 100 inside one
            % wave: 1 failure (a, b). d moved before b (b wave 2, d wave 1):
            % d switches first while b is still on 200: 1 failure.
            [P, E] = test_switch_waves_rev1.diamond();
            W = switch_waves_rev1([], P, E);
            Wd = W; Wd.switch_wave(4) = 2;
            C = check_switch_waves_rev1([], P, E, Wd);
            testCase.verifyFalse(C.all_pass);
            testCase.verifyEqual(C.n_fail, 2);
            testCase.verifyEqual(sort(C.failing.radar_a + "-" + C.failing.radar_b)', ["b-d" "c-d"]);
            Wb = W; Wb.switch_wave(2) = 1;
            C = check_switch_waves_rev1([], P, E, Wb);
            testCase.verifyEqual(C.n_fail, 1);
            Wr = W; Wr.switch_wave = [1; 3; 3; 2];    % d (wave 2) before b and c (wave 3); a still first
            C = check_switch_waves_rev1([], P, E, Wr);
            testCase.verifyEqual(C.n_fail, 2);    % d before b and before c
        end

        function checkCountsMarginRows(testCase)
            % Margin row met, both radars in one wave: 1 failure.
            P = test_switch_waves_rev1.plan(["a" "b"], [10 20], [20 40]);
            E = test_switch_waves_rev1.rows(strings(0, 1), strings(0, 1), zeros(0, 1));
            M = table("a", "b", 1, 1, VariableNames=["a", "b", "soft_mhz", "met"]);
            W = switch_waves_rev1([], P, E, margin=M);
            W.switch_wave(:) = 1;
            C = check_switch_waves_rev1([], P, E, W, margin=M);
            testCase.verifyEqual(C.n_fail, 1);
        end
    end
end
