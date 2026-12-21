classdef test_separation_by_distance_rev1 < matlab.unittest.TestCase
    %TEST_SEPARATION_BY_DISTANCE_REV1 Separation-by-distance table from
    %   made-up link budget rows. Expected values are worked out by hand in
    %   comments.
    %
    %   Records (made up): family B (N1..N5) on the equator at longitude 0,
    %   0.01, 0.02, 0.03, 0.04 deg (all within 4.46 km of each other); B
    %   record F at longitude 4 deg; family A record A1 at 0.005 deg.
    %   Rows: 10 B-to-B pairs among N1..N5 with separations
    %   0 0 0 0 0 0 0 0 10 20 MHz; N1->F 0 and F->N1 0 MHz; A1->N1 30 MHz
    %   (the one A to B pair).
    %   Bins [0 25), [25 400), [400 Inf) km.
    %   prctile puts the p-th percentile of n sorted values at position
    %   n*p/100 + 0.5, interpolating and clamping at the ends:
    %     bin 1, 90th, all pairs: n = 10, position 9.5 -> (10 + 20)/2 = 15
    %     bin 1, 90th, pairs above 0: [10 20], position 2.3 -> 20
    %     bin 1, 100th: 20 (the largest)
    %     bin 3: [0 0] -> 0; none above 0 -> NaN
    %   Rule (never rises with distance; an empty bin takes the farther
    %   value): 90th [15 0 0], 100th [20 0 0].
    %   N1 to F on the WGS84 equator: 6378.137 km * 4*pi/180 = 445.27797 km.

    properties
        folder
        eval_csv
        rec_csv
        base
    end

    methods (TestMethodSetup)
        function make_files(tc)
            here = fileparts(mfilename("fullpath"));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            tc.folder = f.Folder;
            ser = ["N1"; "N2"; "N3"; "N4"; "N5"; "F"; "A1"];
            R = table(ser, zeros(7, 1), [0; 0.01; 0.02; 0.03; 0.04; 4; 0.005], [repmat("B", 6, 1); "A"], ...
                VariableNames=["gmf_serial", "lat_deg", "lon_deg", "family"]);
            tc.rec_csv = fullfile(tc.folder, "records.csv");
            writetable(R, tc.rec_csv);
            tx = ["N1"; "N1"; "N1"; "N1"; "N2"; "N2"; "N2"; "N3"; "N3"; "N4"; "N1"; "F"; "A1"];
            rx = ["N2"; "N3"; "N4"; "N5"; "N3"; "N4"; "N5"; "N4"; "N5"; "N5"; "F"; "N1"; "N1"];
            sep = [0; 0; 0; 0; 0; 0; 0; 0; 10; 20; 0; 0; 30];
            E = table((1:13)', repmat("itm", 13, 1), repmat("icm", 13, 1), tx, rx, sep, ...
                VariableNames=["pair_id", "category", "basis", "tx_serial", "rx_serial", "delta_f_calculated_mhz"]);
            tc.eval_csv = fullfile(tc.folder, "evaluated.csv");
            writetable(E, tc.eval_csv);
            gzip(tc.eval_csv);
            tc.base = {"tx_family", "B", "rx_family", "B", "edges_km", [0 25 400 Inf], "pct", 90, "ceiling_mhz", Inf, "unsolvable_mhz", 300};
        end
    end

    methods
        function T = sbd(tc, varargin)
            a = [tc.base, varargin];
            T = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, a{:});
        end
        function edit(tc, k, col, v)
            E = readtable(tc.eval_csv, TextType="string");
            E.(col)(k) = v;
            writetable(E, tc.eval_csv);
        end
    end

    methods (Test)
        function tableValues(tc)
            [T, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:});
            tc.verifyEqual(height(P), 12);                         % the A row dropped
            tc.verifyEqual(T.n_pairs', [10 0 2]);
            tc.verifyEqual(T.n_need', [2 0 0]);
            tc.verifyEqual(T.share_need_pct', [20 0 0]);
            tc.verifyEqual(T.p_all_mhz(1), 15);                    % (10 + 20)/2
            tc.verifyEqual(T.p_need_mhz(1), 20);                   % clamped at the top
            tc.verifyEqual(T.max_mhz(1), 20);
            tc.verifyTrue(all(isnan([T.p_all_mhz(2), T.p_need_mhz(2), T.max_mhz(2)])));   % empty bin
            tc.verifyEqual(T.p_all_mhz(3), 0);
            tc.verifyTrue(isnan(T.p_need_mhz(3)));
            tc.verifyEqual(T.rule_mhz', [15 0 0]);
        end

        function hundredthIsMax(tc)
            T = tc.sbd("pct", 100);
            tc.verifyEqual(T.p_all_mhz', [20 NaN 0]);
            tc.verifyEqual(T.rule_mhz', [20 0 0]);
        end

        function ruleRaisedByFartherBin(tc)
            % N1->F (bin 3) at 50 MHz: bin 3 [0 50] 90th at 2.3 -> 50; bins 1
            % and 2 take 50 (bin 1's own 15 is lower).
            tc.edit(11, "delta_f_calculated_mhz", 50);
            T = tc.sbd();
            tc.verifyEqual(T.rule_mhz', [50 50 50]);
            tc.verifyGreaterThanOrEqual(T.rule_mhz(1), T.p_all_mhz(1));
        end

        function otherFamilyPair(tc)
            T = tc.sbd("tx_family", "A");
            tc.verifyEqual(T.n_pairs', [1 0 0]);
            tc.verifyEqual(T.p_all_mhz(1), 30);
        end

        function dropsColocated(tc)
            tc.edit(1, "category", "colocated");                   % N1->N2, 0 MHz
            tc.verifyEqual(tc.sbd().n_pairs(1), 9);
            tc.verifyEqual(tc.sbd("keep_colocated", true).n_pairs(1), 10);
        end

        function unsolvableCountsAtLimit(tc)
            % F->N1 unsolvable: bin 3 [0 300] 90th at 2.3 -> 300; rule [300 300 300].
            tc.edit(12, "delta_f_calculated_mhz", NaN);
            tc.edit(12, "basis", "icm_unsolvable");
            T = tc.sbd();
            tc.verifyEqual(T.n_unsolvable', [0 0 1]);
            tc.verifyEqual(T.p_all_mhz(3), 300);
            tc.verifyEqual(T.rule_mhz', [300 300 300]);
        end

        function ceilingCapsEverything(tc)
            % Ceiling 15: bin 1 is 8 zeros, 10, 15 -> 90th (10 + 15)/2 = 12.5;
            % unsolvable F->N1 counts at 15, not 300.
            tc.edit(12, "delta_f_calculated_mhz", NaN);
            tc.edit(12, "basis", "icm_unsolvable");
            T = tc.sbd("ceiling_mhz", 15);
            tc.verifyEqual(T.p_all_mhz(1), 12.5);
            tc.verifyEqual(T.max_mhz(1), 15);
            tc.verifyEqual(T.p_all_mhz(3), 15);
            tc.verifyEqual(T.Properties.UserData.unsolvable_mhz, 15);
        end

        function missingValueStops(tc)
            % A missing separation that is not unsolvable stops the run, with
            % and without a ceiling (min() would have hidden it).
            tc.edit(12, "delta_f_calculated_mhz", NaN);
            tc.verifyError(@() tc.sbd(), "retune:nanSeparation");
            tc.verifyError(@() tc.sbd("ceiling_mhz", 100), "retune:nanSeparation");
        end

        function binEdges(tc)
            % A pair exactly on an edge goes to the upper bin ([lo, hi)); just
            % below the edge it stays in the lower one. Pair N1->F (445.278 km).
            [~, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:});
            row = P.tx_serial == "N1" & P.rx_serial == "F";
            d = P.distance_km(row);
            [~, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:}, edges_km=[0 d Inf]);
            tc.verifyEqual(P.bin(row), 2);
            [~, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:}, edges_km=[0 d * (1 + 1e-9) Inf]);
            tc.verifyEqual(P.bin(row), 1);
            % A pair at 0 km goes to bin 1: N1 to itself is no pair, so use a
            % colocated-free 0 km pair: move N2 onto N1.
            R = readtable(tc.rec_csv, TextType="string");
            R.lon_deg(R.gmf_serial == "N2") = 0;
            writetable(R, tc.rec_csv);
            [~, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:});
            tc.verifyEqual(P.bin(P.tx_serial == "N1" & P.rx_serial == "N2"), 1);
        end

        function beyondLastEdgeStops(tc)
            tc.verifyError(@() tc.sbd("edges_km", [0 25 400]), "retune:outsideBins");
            tc.verifyError(@() tc.sbd("edges_km", [5 25 Inf]), "retune:badEdges");
        end

        function distanceIsWgs84(tc)
            [~, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:});
            d = P.distance_km(P.tx_serial == "N1" & P.rx_serial == "F");
            tc.verifyEqual(d, 6378.137 * 4 * pi / 180, RelTol=1e-9);   % 445.27797 km
        end

        function readsGzipAndTable(tc)
            T1 = tc.sbd();
            T2 = separation_by_distance_rev1([], tc.eval_csv + ".gz", tc.rec_csv, tc.base{:});
            T3 = separation_by_distance_rev1([], sep_distance_read_pairs_rev1(tc.eval_csv), tc.rec_csv, tc.base{:});
            tc.verifyEqual(T2.p_all_mhz, T1.p_all_mhz);
            tc.verifyEqual(T3.p_all_mhz, T1.p_all_mhz);
        end

        function recordErrors(tc)
            R = readtable(tc.rec_csv, TextType="string");
            writetable([R; R(1, :)], tc.rec_csv);
            tc.verifyError(@() tc.sbd(), "retune:duplicateRecord");
            writetable(R(R.gmf_serial ~= "F", :), tc.rec_csv);
            tc.verifyError(@() tc.sbd(), "retune:missingRecord");
        end

        function digitSerialsKeepZeros(tc)
            % Serials made only of digits ("0012") must match as text.
            R = readtable(tc.rec_csv, TextType="string");
            R.gmf_serial = ["0011"; "0012"; "0013"; "0014"; "0015"; "0016"; "0017"];
            writetable(R, tc.rec_csv);
            E = readtable(tc.eval_csv, TextType="string");
            map = dictionary(["N1" "N2" "N3" "N4" "N5" "F" "A1"], ["0011" "0012" "0013" "0014" "0015" "0016" "0017"]);
            E.tx_serial = map(E.tx_serial);
            E.rx_serial = map(E.rx_serial);
            writetable(E, tc.eval_csv, QuoteStrings="all");
            tc.verifyEqual(tc.sbd().n_pairs', [10 0 2]);
        end

        function emptyLastBin(tc)
            % edges [0 25 500 Inf]: F rows (445 km) in bin 2, bin 3 empty ->
            % p_all [15 0 NaN], rule [15 0 0] (not NaN; red team RT-04 M9).
            T = tc.sbd("edges_km", [0 25 500 Inf]);
            tc.verifyTrue(isnan(T.p_all_mhz(3)));
            tc.verifyEqual(T.rule_mhz', [15 0 0]);
        end

        function aboveRuleCount(tc)
            % 90th: bin 1 rule 15, one pair (20 MHz) above it; 100th: none.
            tc.verifyEqual(tc.sbd().n_above_rule', [1 0 0]);
            tc.verifyEqual(tc.sbd("pct", 100).n_above_rule', [0 0 0]);
        end

        function marginPairsCountAtMargin(tc)
            % Stricter list: N1->N2 5 MHz and N2->N3 NaN flag those pairs; N4->N5
            % (20 MHz here) is already above 0, so not a margin pair.
            % Bin 1 becomes 0 x6, 1, 1, 10, 20: n_margin 2, n_need 4;
            % 70th at position 7.5 -> (1 + 1)/2 = 1 (0 without the margin).
            M = table(["N1"; "N2"; "N4"; "N3"], ["N2"; "N3"; "N5"; "N4"], [5; NaN; 3; 0], ...
                VariableNames=["tx_serial", "rx_serial", "delta_f_calculated_mhz"]);
            T0 = tc.sbd("pct", 70);
            tc.verifyEqual(T0.p_all_mhz(1), 0);
            [T, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:}, pct=70, margin_eval=M, margin_mhz=1);
            tc.verifyEqual(T.n_margin', [2 0 0]);
            tc.verifyEqual(T.n_need(1), 4);
            tc.verifyEqual(T.p_all_mhz(1), 1);
            tc.verifyEqual(sort(P.sep_mhz(P.margin))', [1 1]);
            tc.verifyError(@() tc.sbd("margin_mhz", 1), "retune:margin");
        end

        function recordIdsFilter(tc)
            % Keep N1, N2, N3, F: B pairs N1->N2, N1->N3, N2->N3 in bin 1 and
            % N1->F, F->N1 in bin 3.
            T = tc.sbd("record_ids", ["N1"; "N2"; "N3"; "F"]);
            tc.verifyEqual(T.n_pairs', [3 0 2]);
        end

        function missingColumnStops(tc)
            E = readtable(tc.eval_csv, TextType="string");
            writetable(removevars(E, "basis"), tc.eval_csv);
            tc.verifyError(@() tc.sbd(), "retune:missingColumn");
        end

        function plotLineMatchesTable(tc)
            [T, P] = separation_by_distance_rev1([], tc.eval_csv, tc.rec_csv, tc.base{:}, pct=100);
            png = fullfile(tc.folder, "fig.png");
            [~, xy] = plot_separation_by_distance_rev1([], P, T, png, label="B to B");
            tc.verifyTrue(isfile(png));
            % Visible bins start below the axis end (400 km): bins 1 and 2;
            % the line is [0 20; 25 0; 400 0].
            tc.verifyEqual(xy, [0 20; 25 0; 400 0]);
            tc.verifyError(@() plot_separation_by_distance_rev1([], P(P.distance_km > 400, :), T, png, xmax_km=1), ...
                "retune:sepDistancePlot");
        end
    end
end
