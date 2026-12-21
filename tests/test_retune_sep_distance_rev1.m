classdef test_retune_sep_distance_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_SEP_DISTANCE_REV1 The pipeline stage writes one table per
    %   family pair and a summary, from made-up rows (the laydown of
    %   test_separation_by_distance_rev1). Hand values: B to B 100th
    %   percentile by bin [20 NaN 0]; A to B [30 NaN NaN], rule [30 0 0].

    methods (Test)
        function writesTablesAndSummary(tc)
            here = fileparts(mfilename("fullpath"));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            ser = ["N1"; "N2"; "N3"; "N4"; "N5"; "F"; "A1"];
            R = table(ser, zeros(7, 1), [0; 0.01; 0.02; 0.03; 0.04; 4; 0.005], [repmat("B", 6, 1); "A"], ...
                VariableNames=["gmf_serial", "lat_deg", "lon_deg", "family"]);
            rec = fullfile(f, "records.csv");
            writetable(R, rec);
            tx = ["N1"; "N1"; "N1"; "N1"; "N2"; "N2"; "N2"; "N3"; "N3"; "N4"; "N1"; "F"; "A1"];
            rx = ["N2"; "N3"; "N4"; "N5"; "N3"; "N4"; "N5"; "N4"; "N5"; "N5"; "F"; "N1"; "N1"];
            sep = [0; 0; 0; 0; 0; 0; 0; 0; 10; 20; 0; 0; 30];
            E = table((1:13)', repmat("itm", 13, 1), repmat("icm", 13, 1), tx, rx, sep, ...
                VariableNames=["pair_id", "category", "basis", "tx_serial", "rx_serial", "delta_f_calculated_mhz"]);
            ev = fullfile(f, "lb_evaluated.csv");
            writetable(E, ev);
            out = fullfile(f, "sd");
            S = retune_sep_distance_rev1([], ev, rec, out, "run9", tx_family=["B"; "A"; "A"], rx_family=["B"; "B"; "A"], ...
                bin_km=25, max_km=25, pct=100, ceiling_mhz=100, unsolvable_mhz=300, figures=false);
            % bins [0 25), [25 Inf): B to B [20 0], A to B [30 NaN]
            tc.verifyTrue(isfile(fullfile(out, "sep_distance_b_to_b_run9.csv")));
            tc.verifyTrue(isfile(fullfile(out, "sep_distance_a_to_b_run9.csv")));
            tc.verifyTrue(isfile(fullfile(out, "sep_distance_summary_run9.csv")));
            tc.verifyEqual(height(S), 4);                          % A to A has no pair: skipped
            tc.verifyFalse(isfile(fullfile(out, "sep_distance_a_to_a_run9.csv")));
            bb = S(S.tx_family == "B", :);
            tc.verifyEqual(bb.p_all_mhz', [20 0]);
            ab = S(S.tx_family == "A", :);
            tc.verifyEqual(ab.rule_mhz', [30 0]);
            % The comparison figure: one line per pair, each its rule_mhz.
            [~, xy] = plot_sep_distance_compare_rev1([], S, fullfile(out, "cmp.png"));
            tc.verifyTrue(isfile(fullfile(out, "cmp.png")));
            tc.verifyEqual(numel(xy), 2);
            % Axis ends at the last finite edge (25 km), so only bin 1 shows:
            % B to B [0 20; 25 20], A to B [0 30; 25 30].
            tc.verifyEqual(xy{1}, [0 20; 25 20]);
            tc.verifyEqual(xy{2}, [0 30; 25 30]);                   % A to B
            tc.verifyError(@() retune_sep_distance_rev1([], ev, rec, out, "x", tx_family="B", rx_family="B", ...
                bin_km=25, max_km=30, pct=100, ceiling_mhz=100, unsolvable_mhz=300), "retune:sepDistance");
        end

        function noMarginCompanion(tc)
            % With a margin, the stage also writes the tables without it
            % (Nick, December 21, 2026: "Make another figure like figure 4
            % with no 1mhz margin"). Margin list: N1->F (0 MHz in the
            % baseline, 444 km, bin 2) flagged at 2 MHz, so it counts at
            % 1 MHz. Hand values, B to B rule by bin [0 25), [25 Inf):
            % with the margin [20 1]; without [20 0]. A to B [30 0] both.
            here = fileparts(mfilename("fullpath"));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
            f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            [ev, rec] = make_laydown(f);
            M = table(1, "itm", "icm", "N1", "F", 2, ...
                VariableNames=["pair_id", "category", "basis", "tx_serial", "rx_serial", "delta_f_calculated_mhz"]);
            mg = fullfile(f, "margin_evaluated.csv");
            writetable(M, mg);
            out = fullfile(f, "sd");
            S = retune_sep_distance_rev1([], ev, rec, out, "run9", tx_family=["B"; "A"], rx_family=["B"; "B"], ...
                bin_km=25, max_km=25, pct=100, ceiling_mhz=100, unsolvable_mhz=300, margin_eval=mg, margin_mhz=1);
            tc.verifyEqual(S.rule_mhz(S.tx_family == "B")', [20 1]);
            nm = fullfile(out, "sep_distance_summary_nomargin_run9.csv");
            tc.verifyTrue(isfile(nm));
            tc.verifyTrue(isfile(fullfile(out, "sep_distance_compare_run9.png")));
            tc.verifyTrue(isfile(fullfile(out, "sep_distance_compare_nomargin_run9.png")));
            S0 = readtable(nm, TextType="string");
            tc.verifyEqual(S0.rule_mhz(S0.tx_family == "B")', [20 0]);
            tc.verifyEqual(S0.rule_mhz(S0.tx_family == "A")', [30 0]);
            tc.verifyEqual(sum(S0.n_margin), 0);
            % No margin asked: no companion files.
            out2 = fullfile(f, "sd2");
            retune_sep_distance_rev1([], ev, rec, out2, "run9", tx_family="B", rx_family="B", ...
                bin_km=25, max_km=25, pct=100, ceiling_mhz=100, unsolvable_mhz=300, figures=false);
            tc.verifyFalse(isfile(fullfile(out2, "sep_distance_summary_nomargin_run9.csv")));
        end
    end
end

function [ev, rec] = make_laydown(f)
% The laydown of writesTablesAndSummary, written to folder f.
ser = ["N1"; "N2"; "N3"; "N4"; "N5"; "F"; "A1"];
R = table(ser, zeros(7, 1), [0; 0.01; 0.02; 0.03; 0.04; 4; 0.005], [repmat("B", 6, 1); "A"], ...
    VariableNames=["gmf_serial", "lat_deg", "lon_deg", "family"]);
rec = fullfile(f, "records.csv");
writetable(R, rec);
tx = ["N1"; "N1"; "N1"; "N1"; "N2"; "N2"; "N2"; "N3"; "N3"; "N4"; "N1"; "F"; "A1"];
rx = ["N2"; "N3"; "N4"; "N5"; "N3"; "N4"; "N5"; "N4"; "N5"; "N5"; "F"; "N1"; "N1"];
sep = [0; 0; 0; 0; 0; 0; 0; 0; 10; 20; 0; 0; 30];
E = table((1:13)', repmat("itm", 13, 1), repmat("icm", 13, 1), tx, rx, sep, ...
    VariableNames=["pair_id", "category", "basis", "tx_serial", "rx_serial", "delta_f_calculated_mhz"]);
ev = fullfile(f, "lb_evaluated.csv");
writetable(E, ev);
end
