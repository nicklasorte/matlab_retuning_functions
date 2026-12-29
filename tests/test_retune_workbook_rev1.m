classdef test_retune_workbook_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_WORKBOOK_REV1 The link budget and frequency workbook, on made-up radars.
    %   Transmit power, transmit loss, receive loss, receiver noise:
    %     ASR 80 dBm, 2 dB, 2 dB, -110 dBm;  WX 90 dBm, 1 dB, 3 dB, -113 dBm
    %   Mutual gain 30 dBi. On-tune rejection: ASR>ASR 3, ASR>WX 4, WX>ASR 2 dB.
    %   Records (MHz): A1 2710 and A2 2750 (radar A), N1 2720 (WX), B1 2780, C1 2950.
    %   I/N on one channel, by hand (power - loss + gain - path loss - loss - rejection - noise):
    %     A1>N1  80-2+30-214-3-4+113 =   0      above -6, needs 0 MHz at +10
    %     A2>N1  the same path         =   0
    %     N1>A1  90-1+30-229-2-2+110 =  -4      above -6, needs 0 MHz
    %     N1>A2  the same path         =  -4
    %     A1>B1  80-2+30-100-2-3+110 = 113      no separation works (NaN)
    %     B1>A1  the same              = 113, calculated 40 MHz
    %     B1>C1  the same              = 113, calculated 150 MHz
    %     C1>B1  80-2+30-219-2-3+110 =  -6      at the level, not above: left out
    %     N1>C1  90-1+30-213-2-2+110 =  12, calculated 5 MHz
    %     C1>N1  80-2+30-215-3-4+113 =  -1      needs 0 MHz, its reverse 5

    properties
        gmf
        ev
        gain
        otr
        sys
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function inputs(testCase)
            id = ["A1"; "A2"; "N1"; "B1"; "C1"];
            testCase.gmf = table(id, [1; 1; 2; 3; 4], ["ASR"; "ASR"; "WX"; "ASR"; "ASR"], ["LA"; "LA"; "LN"; "LB"; "LC"], ...
                ["ATC"; "ATC"; "NEXRAD"; "ATC"; "ATC"], ["X"; "X"; "Y"; "Z"; "X"], ["Alpha"; "Alpha"; "Nova"; "B & Co"; "Cee"], ["AA"; "AA"; "BB"; "CC"; "DD"], ...
                [40; 40; 41; 42; 43], [-100; -100; -101; -102; -103], [10; 10; 20; 30; 40], [2710; 2750; 2720; 2780; 2950], ...
                VariableNames=["gmf_serial", "site_id", "radar_type", "location_key", "family", "agency", "city", "state", "lat_deg", "lon_deg", "ant_height_m", "gmf_freq_mhz"]);
            tx = ["A1"; "A2"; "N1"; "N1"; "A1"; "B1"; "B1"; "C1"; "N1"; "C1"; "A1"; "A2"];
            rx = ["N1"; "N1"; "A1"; "A2"; "B1"; "A1"; "C1"; "B1"; "C1"; "N1"; "A2"; "C1"];
            pl = [214; 214; 229; 229; 100; 100; 100; 219; 213; 215; NaN; NaN];
            calc = [0; 0; 0; 0; NaN; 40; 150; 0; 5; 0; 30; 0];   % A1>A2 is one radar, A2>C1 is outside the screen
            % I/N before rejection: the hand values above plus the rejection.
            no_fdr = [4; 4; -2; -2; 116; 116; 116; -3; 14; 3; NaN; NaN];
            df = abs([10; 30; 10; 30; 70; 70; 170; 170; 230; 230; 40; 200]);
            testCase.ev = table(tx, rx, typ(tx), typ(rx), calc, df, repmat(10, 12, 1), no_fdr, repmat(50, 12, 1), no_fdr - 50, ...
                VariableNames=["tx_serial", "rx_serial", "tx_type", "rx_type", "delta_f_calculated_mhz", "delta_f_current_mhz", "in_db", "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db"]);
            ok = isfinite(pl);
            n = nnz(ok);
            wx = typ(tx(ok)) == "WX" | typ(rx(ok)) == "WX";
            m = repmat("synchronized rotation, made up", n, 1); m(wx) = "independent rotation";
            p = repmat(99.99, n, 1); p(wx) = 99;
            testCase.gain = table(tx(ok), rx(ok), 100 + (1:n)', pl(ok), repmat(30, n, 1), p, m, (1:n)' / 10, -(1:n)' / 100, ...
                VariableNames=["tx_serial", "rx_serial", "distance_km", "pathloss_db", "mag_dbi", "pct", "mac_method", "elev_tx_deg", "elev_rx_deg"]);
            testCase.otr = table(["ASR"; "ASR"; "WX"; "WX"], ["ASR"; "WX"; "ASR"; "WX"], [3; 4; 2; 1], VariableNames=["tx_type", "rx_type", "otr_db"]);
            testCase.sys = table(["ASR"; "WX"], [80; 90], [2; 1], [34; 45], [1; 0.6], [4; 3], [-110; -113], [2; 3], [34; 45], ...
                VariableNames=["radar_type", "tx_peak_power_dbm", "tx_loss_db", "tx_mainbeam_gain_dbi", "rx_bandwidth_mhz", "rx_noise_figure_db", "rx_noise_dbm", "rx_loss_db", "rx_mainbeam_gain_dbi"]);
        end
    end

    methods
        function T = rows(testCase, varargin)
            T = link_budget_pair_rows_rev1([], testCase.gmf, testCase.ev, testCase.gain, testCase.otr, testCase.sys, ...
                "screen_in_db", -6, "ceiling_mhz", 100, "cap_from_mhz", 100, "margin_mhz", 1, varargin{:});
        end

        function r = row(~, T, a, b)
            r = T(T.tx_serial == a & T.rx_serial == b, :);
        end

        function d = write_plan(testCase, name, id, new, released, rel_ser)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            d = string(fullfile(f, name));
            mkdir(d);
            [~, k] = ismember(id, testCase.gmf.gmf_serial);
            P = table(id, testCase.gmf.gmf_freq_mhz(k), rel_ser, released, new, ones(numel(id), 1), ...
                VariableNames=["radar_id", "current_freq_mhz", "released_serials", "released", "new_freq_mhz", "switch_wave"]);
            writetable(P, fullfile(d, "plan_" + name + ".csv"));
        end
    end

    methods (Test)
        function interference_by_hand(testCase)
            T = testCase.rows();
            testCase.verifyEqual(height(T), 9);       % 10 screened pairs less C1>B1 (at -6)
            testCase.verifyEqual(a_today(T), 0 + 4 - 50);    % A1>N1: 0 + rejection 4 - FDR today 50
            a = testCase.row(T, "A1", "N1");
            testCase.verifyEqual(a.i_n_on_tune_db, 0, AbsTol=1e-9);
            testCase.verifyEqual(a.interference_dbm, -113, AbsTol=1e-9);    % 80-2+30-214-3-4
            testCase.verifyEqual(testCase.row(T, "N1", "A1").i_n_on_tune_db, -4, AbsTol=1e-9);
            testCase.verifyEqual(testCase.row(T, "N1", "C1").i_n_on_tune_db, 12, AbsTol=1e-9);
            testCase.verifyEqual(testCase.row(T, "A1", "B1").i_n_on_tune_db, 113, AbsTol=1e-9);
            testCase.verifyEmpty(testCase.row(T, "C1", "B1"));
            % Takeoff angles: row k of the gain table has k/10 and -k/100 deg.
            % A1>N1 is row 1 and N1>A1 is row 3, whatever the sort order.
            testCase.verifyEqual([a.elev_tx_deg a.elev_rx_deg], [0.1 -0.01], AbsTol=1e-12);
            b = testCase.row(T, "N1", "A1");
            testCase.verifyEqual([b.elev_tx_deg b.elev_rx_deg], [0.3 -0.03], AbsTol=1e-12);
            testCase.verifyEqual([a.tx_peak_power_dbm a.tx_loss_db a.rx_loss_db a.rx_noise_dbm a.otr_db], [80 2 3 -113 4]);
        end

        function separations_by_hand(testCase)
            % ceiling: NaN and 150 become 100. Cap: A and B are at least
            % |2750-2780| = 30 apart today, so A1>B1 takes 30; B and C are 170
            % apart, so B1>C1 stays 100; B1>A1 (40) is below 100, so no cap.
            T = testCase.rows();
            g = @(a, b) testCase.row(T, a, b);
            v = @(r) [r.calculated_mhz r.ceiling_mhz r.hybrid_mhz r.pair_hybrid_mhz r.with_margin_mhz];
            testCase.verifyEqual(v(g("A1", "B1")), [NaN 100 30 40 40]);
            testCase.verifyEqual(v(g("B1", "A1")), [40 40 40 40 40]);
            testCase.verifyEqual(v(g("B1", "C1")), [150 100 100 100 100]);
            testCase.verifyEqual(v(g("N1", "C1")), [5 5 5 5 5]);
            testCase.verifyEqual(v(g("A1", "N1")), [0 0 0 0 1]);
            testCase.verifyEqual(v(g("C1", "N1")), [0 0 0 5 5]);     % not a margin pair: N1>C1 needs 5
            testCase.verifyFalse(g("C1", "N1").margin);
            testCase.verifyEqual([g("A1", "B1").set_by, g("B1", "A1").set_by, g("B1", "C1").set_by, g("A1", "N1").set_by], ...
                ["Today's separation", "Calculated", "Ceiling", "None needed"]);
            testCase.verifyEqual(sort(T.tx_serial(T.margin) + T.rx_serial(T.margin))', ["A1N1", "A2N1", "N1A1", "N1A2"]);
        end

        function a_listed_pair_takes_todays_separation(testCase)
            % A and B are 30 MHz apart today: B1>A1 (calculated 40, below the
            % ceiling) becomes 30 when the pair is listed, in either order.
            for p = {["A2", "B1"], ["B1", "A1"]}
                T = testCase.rows("todays_pairs", p{1});
                r = testCase.row(T, "B1", "A1");
                testCase.verifyEqual([r.calculated_mhz r.ceiling_mhz r.hybrid_mhz r.pair_hybrid_mhz], [40 40 30 30]);
                testCase.verifyEqual(r.set_by, "Today's separation (listed pair)");
                testCase.verifyEqual(testCase.row(T, "B1", "C1").hybrid_mhz, 100);
            end
        end

        function a_listed_pair_never_gets_more(testCase)
            % A1>N1 needs 0 MHz; the radars are 10 MHz apart today: still 0.
            r = testCase.row(testCase.rows("todays_pairs", ["A1", "N1"]), "A1", "N1");
            testCase.verifyEqual(r.hybrid_mhz, 0);
            testCase.verifyEqual(r.set_by, "None needed");
        end

        function separation_at_the_ceiling_is_calculated(testCase)
            % B1>C1 calculated at exactly 100 MHz; today's 170 is no cap.
            testCase.ev.delta_f_calculated_mhz(7) = 100;
            testCase.verifyEqual(testCase.row(testCase.rows(), "B1", "C1").set_by, "Calculated");
        end

        function radars_at_one_place_get_a_row(testCase)
            % D1 is a second radar at C1's spot: the link budget gives 30 MHz
            % and no I/N. The two channels of radar A (A1>A2) get no row.
            testCase.gmf = [testCase.gmf; testCase.gmf(5, :)];
            testCase.gmf.gmf_serial(6) = "D1"; testCase.gmf.site_id(6) = 5; testCase.gmf.location_key(6) = "LD";
            e = testCase.ev([11; 11], :);
            e.tx_serial = ["C1"; "D1"]; e.rx_serial = ["D1"; "C1"];
            testCase.ev = [testCase.ev; e];
            T = testCase.rows();
            r = testCase.row(T, "C1", "D1");
            testCase.verifyEqual([height(T), r.calculated_mhz, r.hybrid_mhz, r.with_margin_mhz], [11 30 30 30]);
            testCase.verifyTrue(all(isnan([r.i_n_on_tune_db, r.pathloss_db, r.mag_dbi, r.elev_tx_deg, r.elev_rx_deg])));
            testCase.verifyEqual([r.set_by, r.gain_basis], ["Same place", "None: same place"]);
            testCase.verifyEqual(T.tx_serial(end - 1:end), ["C1"; "D1"]);       % after the rows with an I/N
            d = testCase.write_plan("p1", ["A1"; "N1"; "B1"; "C1"; "D1"], [2850; 2910; 2800; 2950; 2980], zeros(5, 1), ["A2"; ""; ""; ""; ""]);
            E = table(["A1"; "B1"; "B1"; "N1"; "C1"; "D1"], ["B1"; "A1"; "C1"; "C1"; "D1"; "C1"], [30; 40; 100; 5; 30; 30], VariableNames=["tx", "rx", "required_mhz"]);
            writetable(E, fullfile(d, "edges_p1.csv"));
            testCase.verifyEqual(check_workbook_against_plan_rev1([], T, testCase.gmf, d).separations, 6);
        end

        function type_pair_with_no_row_uses_the_largest_gain(testCase)
            % A WX>WX pair was left out and no WX>WX pair has a gain. With 90
            % dBi of main beams and the table's largest gain, 30, it reaches
            % 10 + 30 - 90 = -50 dB: fine. With main beams of 10 dBi each it
            % could reach 20 dB.
            testCase.gmf = [testCase.gmf; testCase.gmf(3, :)];
            testCase.gmf.gmf_serial(6) = "N2"; testCase.gmf.site_id(6) = 9; testCase.gmf.location_key(6) = "LQ";
            e = testCase.ev(12, :);
            e.tx_serial = "N1"; e.rx_serial = "N2"; e.tx_type = "WX"; e.rx_type = "WX";
            testCase.ev = [testCase.ev; e];
            testCase.verifyEqual(height(testCase.rows()), 9);
            % The largest gain counts, not another pair's 30.
            sys0 = testCase.sys;
            testCase.gain.mag_dbi(1) = 100;         % 10 + 100 - 90 = 20 dB
            testCase.ev.i_n_no_fdr_db(1) = testCase.ev.i_n_no_fdr_db(1) + 70;
            testCase.verifyError(@() testCase.rows(), "retune:workbook");
            testCase.gain.mag_dbi(1) = 30;
            testCase.ev.i_n_no_fdr_db(1) = testCase.ev.i_n_no_fdr_db(1) - 70;
            testCase.sys = sys0;
            testCase.sys.tx_mainbeam_gain_dbi(2) = 10; testCase.sys.rx_mainbeam_gain_dbi(2) = 10;
            testCase.sys.tx_mainbeam_gain_dbi(1) = 80; testCase.sys.rx_mainbeam_gain_dbi(1) = 80;
            testCase.verifyError(@() testCase.rows(), "retune:workbook");
        end

        function type_pair_uses_its_own_gain(testCase)
            % A2>C1 (ASR>ASR) was left out: 10 + 30 - 68 = -28 dB, fine. The
            % 100 dBi of A1>N1 (ASR>WX) isn't its gain; it would give 42 dB.
            testCase.gain.mag_dbi(1) = 100;
            testCase.ev.i_n_no_fdr_db(1) = testCase.ev.i_n_no_fdr_db(1) + 70;
            testCase.verifyEqual(height(testCase.rows()), 9);
        end

        function interference_inside_one_radar_stops(testCase)
            testCase.ev.i_n_no_fdr_db(11) = 0;      % A1>A2
            msg = "";
            try testCase.rows(); catch e, msg = string(e.message); end
            testCase.verifySubstring(msg, "inside one radar");
        end

        function no_cap_keeps_the_ceiling(testCase)
            T = testCase.rows(cap_from_mhz=Inf);
            testCase.verifyEqual(testCase.row(T, "A1", "B1").hybrid_mhz, 100);
        end

        function gain_basis(testCase)
            T = testCase.rows();
            testCase.verifyEqual(testCase.row(T, "A1", "N1").gain_basis, "99%");
            testCase.verifyEqual(testCase.row(T, "A1", "B1").gain_basis, "Synchronized, worst case");
        end

        function screen_too_tight_stops(testCase)
            % Main beams 34+34 = 68 dBi. With a mutual gain of 60 a pair left
            % out at +10 dB could still reach 10 - 8 = +2 dB, above -6.
            testCase.gain.mag_dbi(:) = 60;
            testCase.ev.i_n_no_fdr_db = testCase.ev.i_n_no_fdr_db + 30;
            testCase.verifyError(@() testCase.rows(), "retune:workbook");
        end

        function terms_must_rebuild_the_i_n(testCase)
            testCase.sys.tx_loss_db(1) = 3;
            testCase.verifyError(@() testCase.rows(), "retune:workbook");
        end

        function missing_gain_stops(testCase)
            testCase.gain(1, :) = [];
            testCase.verifyError(@() testCase.rows(), "retune:workbook");
        end

        function plan_rows(testCase)
            % A2 released before the plan, B1 released in it, C1 stays.
            d = testCase.write_plan("p1", ["A1"; "N1"; "B1"; "C1"], [2850; 2910; 2780; 2950], [0; 0; 1; 0], ["A2"; ""; ""; ""]);
            F = plan_frequency_rows_rev1([], testCase.gmf, d);
            testCase.verifyEqual(F.gmf_serial, testCase.gmf.gmf_serial);
            testCase.verifyEqual(F.new_freq_mhz, [2850; NaN; 2910; NaN; 2950]);
            testCase.verifyEqual(F.change_mhz, [140; NaN; 190; NaN; 0]);
            testCase.verifyEqual(F.status, ["Retuned"; "Released"; "Retuned"; "Released"; "Stays"]);
            testCase.verifyEqual(F.switch_wave, [1; NaN; 1; NaN; NaN]);
        end

        function released_records_go_off_before_wave_1(testCase)
            % The plan sheet: A2 (released before the plan) and B1 (released
            % in it) show 0; retuned records show wave 1; C1 stays: blank.
            d = testCase.write_plan("p1", ["A1"; "N1"; "B1"; "C1"], [2850; 2910; 2780; 2950], [0; 0; 1; 0], ["A2"; ""; ""; ""]);
            x = fullfile(d, "w.xlsx");
            fam = unique(string(testCase.gmf.family)) + "/*";
            write_retune_workbook_rev1([], x, testCase.gmf, testCase.rows(), "Plan", d, groups=[fam, repmat("All", numel(fam), 1)]);
            R = readtable(x, Sheet="Plan", TextType="string", VariableNamingRule="preserve");
            w = R.("Switch wave (0: off before wave 1)");
            [~, k] = ismember(["A1"; "A2"; "N1"; "B1"; "C1"], R.("GMF serial"));
            testCase.verifyEqual(w(k), [1; 0; 1; 0; NaN]);
            L = readtable(x, Sheet="Link budget", TextType="string", VariableNamingRule="preserve");
            testCase.verifyTrue(ismember("Margin pair (released records included)", string(L.Properties.VariableNames)));
        end

        function plan_must_cover_every_record(testCase)
            d = testCase.write_plan("p1", ["A1"; "N1"; "B1"], [2850; 2910; 2800], [0; 0; 0], ["A2"; ""; ""]);
            testCase.verifyError(@() plan_frequency_rows_rev1([], testCase.gmf, d), "retune:workbook");
        end

        function plan_with_another_radar_list_stops(testCase)
            d = testCase.write_plan("p1", ["A1"; "N1"; "B1"; "C1"], [2850; 2910; 2800; 2950], [0; 0; 0; 0], ["A2"; ""; ""; ""]);
            testCase.gmf.gmf_freq_mhz(1) = 2715;       % today's frequency differs from the plan's
            testCase.verifyError(@() plan_frequency_rows_rev1([], testCase.gmf, d), "retune:workbook");
        end

        function format_keeps_values(testCase)
            f = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            x = fullfile(f, "t.xlsx");
            T = table([1.23456; NaN; -3], ["a & b"; "C   1"; missing], [2710; 0; 5], VariableNames=["Loss (dB)", "City", "N"]);
            writetable(T, x, Sheet="One");
            writetable(T(1:2, :), x, Sheet="Two");
            format_workbook_rev1([], x, {[12 20 8], [10 10 10]}, {[1 NaN 0], [NaN NaN NaN]}, page_header="MADE UP");
            for s = ["One", "Two"]
                R = readtable(x, Sheet=s, TextType="string", VariableNamingRule="preserve");
                n = height(R);
                testCase.verifyEqual(string(R.Properties.VariableNames), ["Loss (dB)", "City", "N"]);
                testCase.verifyEqual(R{:, 1}, T{1:n, 1}, AbsTol=1e-12);
                testCase.verifyEqual(R{1:2, 2}, T{1:2, 2});
                testCase.verifyEqual(R{:, 3}, T{1:n, 3});
            end
            d = fullfile(f, "u");
            u = string(unzip(x, d));
            s1 = fileread(u(endsWith(u, "sheet1.xml")));
            u2 = extractAfter(u, "/u/"); if ispc, u2 = extractAfter(u, "\u\"); end
            testCase.verifyTrue(all(ismember(["[Content_Types].xml", fullfile("_rels", ".rels"), fullfile("xl", "workbook.xml")], u2)));
            % Styles 0 and 1 are writetable's, 2 the header, 3 no decimals, 4 one decimal.
            testCase.verifySubstring(s1, '<c r="A1" s="2"');
            testCase.verifySubstring(s1, '<c r="A2" s="4"');
            testCase.verifySubstring(s1, '<c r="B2" s="0"');
            testCase.verifySubstring(s1, '<c r="C2" s="3"');
            st = fileread(u(endsWith(u, "styles.xml")));
            n = str2double(extractBetween(string(st), "<cellXfs count=""", """"));
            testCase.verifyEqual(count(extractBetween(string(st), "<cellXfs", "</cellXfs>"), "<xf "), n);
            x3 = regexp(st, '<xf [^>]*?(?:/>|>.*?</xf>)', "match");
            testCase.verifySubstring(st, '<numFmt numFmtId="200" formatCode="0"/><numFmt numFmtId="201" formatCode="0.0"/>');
            testCase.verifySubstring(x3{2 + 4}, 'numFmtId="201"');      % after one cellStyleXfs entry
            % Element order of the worksheet schema.
            p = cellfun(@(t) strfind(s1, t), {'<sheetViews>', '<sheetFormatPr', '<cols>', '<sheetData>', '<autoFilter', '<pageMargins', '<pageSetup', '<headerFooter>'});
            testCase.verifyTrue(issorted(p, "strictascend"));
            testCase.verifyEqual(count(string(s1), "<col "), 3);
            testCase.verifySubstring(s1, 'state="frozen"');
            testCase.verifySubstring(s1, '<autoFilter ref="A1:C4"/>');
            testCase.verifySubstring(s1, 'MADE UP');
        end

        function sheet_name_with_a_greater_than_sign(testCase)
            x = fullfile(string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder), "t.xlsx");
            writetable(table(1, VariableNames="N"), x, Sheet="a>b");
            format_workbook_rev1([], x, {8}, {0});
            testCase.verifyEqual(readtable(x, Sheet="a>b").N, 1);
        end

        function long_header_of_ampersands_stops(testCase)
            x = fullfile(string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder), "t.xlsx");
            writetable(table(1, VariableNames="N"), x);
            testCase.verifyError(@() format_workbook_rev1([], x, {8}, {0}, page_header=string(repmat('&', 1, 126))), "retune:workbook");
        end

        function whole_workbook(testCase)
            f = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            d1 = testCase.write_plan("p1", ["A1"; "N1"; "B1"; "C1"], [2850; 2910; 2800; 2950], [0; 0; 0; 0], ["A2"; ""; ""; ""]);
            d2 = testCase.write_plan("p2", ["A1"; "A2"; "N1"; "B1"; "C1"], [2850; 2890; 2910; 2800; 2950], zeros(5, 1), strings(5, 1));
            T = testCase.rows();
            out = fullfile(f, "w.xlsx");
            write_retune_workbook_rev1([], out, testCase.gmf, T, ["Plan 1", "Plan 2"], [d1, d2], ...
                groups=["ATC/X", "Civil"; "ATC/*", "Other"; "NEXRAD/*", "Weather"], page_header="MADE UP");
            testCase.verifyEqual(sheetnames(out), ["Link budget"; "Plan 1"; "Plan 2"]);
            R = readtable(out, Sheet="Link budget", TextType="string", VariableNamingRule="preserve");
            testCase.verifyEqual(height(R), 9);
            % "I/N today", column AJ (36), shows 1 decimal: style 4 (header 2,
            % then 0, 1, 2 and 4 decimals).
            testCase.verifyEqual(string(R.Properties.VariableNames{36}), "I/N today (dB)");
            u = string(unzip(out, fullfile(f, "u")));
            testCase.verifySubstring(fileread(u(endsWith(u, "sheet1.xml"))), '<c r="AJ2" s="4"');
            testCase.verifyEqual(unique(R.("Interferer group"))', ["Civil", "Other", "Weather"]);
            r = R(R.("Interferer GMF serial") == "A1" & R.("Victim GMF serial") == "B1", :);
            testCase.verifyEqual(r.("Hybrid separation (MHz)"), 30);
            testCase.verifyTrue(isnan(r.("Calculated separation (MHz); blank: none works")));
            % Every number column by its header: A1>B1, 80-2+30-100-2-3 = 3 dBm.
            h = ["Interferer frequency today (MHz)", "Victim frequency today (MHz)", "Victim latitude (deg)", "Victim longitude (deg)", "Victim antenna height (m)", ...
                "Distance (km)", "Transmit peak power (dBm)", "Transmit loss (dB)", "Mutual antenna gain (dBi)", "Path loss (dB)", "Transmitter takeoff angle (deg above horizontal)", "Receiver takeoff angle (deg above horizontal)", "Receive loss (dB)", "On-tune rejection (dB)", ...
                "Interference on one channel (dBm)", "Receiver bandwidth (MHz)", "Receiver noise figure (dB)", "Receiver noise (dBm)", "I/N on one channel (dB)", ...
                "Separation today (MHz)", "Frequency-dependent rejection today (dB)", "I/N today (dB)", "Calculated separation with the ceiling (MHz)", ...
                "Hybrid, larger of both directions (MHz)", "Separation with the margin (MHz)"];
            testCase.verifyEqual(r{1, h}, [2710 2780 42 -102 30 105 80 2 30 100 0.5 -0.05 2 3 3 1 4 -110 113 70 50 66 100 40 40], AbsTol=1e-9);
            testCase.verifyEqual(r.("Victim city"), "B & Co");
            P = readtable(out, Sheet="Plan 1", TextType="string", VariableNamingRule="preserve");
            testCase.verifyEqual(P.("New frequency (MHz)"), [2850; NaN; 2910; 2800; 2950]);
            P = readtable(out, Sheet="Plan 2", TextType="string", VariableNamingRule="preserve");
            testCase.verifyEqual(P.("New frequency (MHz)"), [2850; 2890; 2910; 2800; 2950]);
        end

        function record_without_a_group_stops(testCase)
            f = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.verifyError(@() write_retune_workbook_rev1([], fullfile(f, "w.xlsx"), testCase.gmf, testCase.rows(), ...
                strings(1, 0), strings(1, 0), groups=["ATC/*", "Radar"]), "retune:workbook");
        end

        function failed_write_keeps_the_old_file(testCase)
            f = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            out = fullfile(f, "w.xlsx");
            writelines("old", out);
            testCase.verifyError(@() write_retune_workbook_rev1([], out, testCase.gmf, testCase.rows(), "P", fullfile(f, "none"), ...
                groups=["ATC/*", "A"; "NEXRAD/*", "N"]), "retune:workbook");
            testCase.verifyEqual(readlines(out, EmptyLineRule="skip"), "old");
            testCase.verifyNumElements(dir(fullfile(f, "*.xlsx")), 1);
        end

        function failed_final_move_keeps_the_old_file(testCase)
            % The last step renames a finished copy, so a copy that can't be
            % made leaves the old file. Here the folder takes no new files.
            testCase.assumeTrue(isunix, "folder permissions");
            f = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            out = fullfile(f, "w.xlsx");
            src = string(tempname) + ".xlsx";
            writelines("new", src);
            writelines("old", out);
            replace_file_rev1([], src, out);
            testCase.verifyEqual(readlines(out, EmptyLineRule="skip"), "new");
            fileattrib(f, "-w");
            testCase.addTeardown(@() fileattrib(f, "+w"));
            writelines("newer", src);
            testCase.verifyError(@() replace_file_rev1([], src, out), "retune:workbook");
            testCase.verifyEqual(readlines(out, EmptyLineRule="skip"), "new");
            testCase.verifyNumElements(dir(fullfile(f, "*.xlsx")), 1);
            % A copy that works and a rename that doesn't (the old file is
            % locked): no part file stays.
            fileattrib(f, "+w");
            if ismac
                system("chflags uchg """ + out + """");
                testCase.addTeardown(@() system("chflags nouchg """ + out + """"));
                testCase.verifyError(@() replace_file_rev1([], src, out), "retune:workbook");
                testCase.verifyEqual(readlines(out, EmptyLineRule="skip"), "new");
                testCase.verifyEmpty(dir(fullfile(f, "part_*")));
                system("chflags nouchg """ + out + """");
            end
            delete(src);
        end

        function plan_checks_catch_a_mismatch(testCase)
            % The plan's own separations and margin pairs, by hand: records in
            % the plan are A1, N1, B1, C1.
            d = testCase.write_plan("p1", ["A1"; "N1"; "B1"; "C1"], [2850; 2910; 2800; 2950], [0; 0; 0; 0], ["A2"; ""; ""; ""]);
            E = table(["A1"; "B1"; "B1"; "N1"], ["B1"; "A1"; "C1"; "C1"], [30; 40; 100; 5], VariableNames=["tx", "rx", "required_mhz"]);
            writetable(E, fullfile(d, "edges_p1.csv"));
            % A plan that keeps both channels of radar A also has their pair
            % offset (A1>A2). It isn't a link budget pair, so it isn't compared:
            % 30, 40, 100, 5 and nothing from A2 (its rows need 0 MHz).
            d2 = testCase.write_plan("p2", ["A1"; "A2"; "N1"; "B1"; "C1"], [2850; 2890; 2910; 2800; 2950], zeros(5, 1), strings(5, 1));
            writetable([E; {"A1", "A2", 40}], fullfile(d2, "edges_p2.csv"));
            testCase.verifyEqual(check_workbook_against_plan_rev1([], testCase.rows(), testCase.gmf, d2).separations, 4);
            M = table("A1", "N1", 1, VariableNames=["a", "b", "soft_mhz"]);
            writetable(M, fullfile(d, "margin_p1.csv"));
            T = testCase.rows();
            n = check_workbook_against_plan_rev1([], T, testCase.gmf, d);
            testCase.verifyEqual([n.separations, n.margin_pairs], [4 1]);
            E.required_mhz(1) = 31;
            writetable(E, fullfile(d, "edges_p1.csv"));
            testCase.verifyError(@() check_workbook_against_plan_rev1([], T, testCase.gmf, d), "retune:workbook");
            E.required_mhz(1) = 30; writetable(E, fullfile(d, "edges_p1.csv"));
            M = [M; {"A1", "C1", 1}];
            writetable(M, fullfile(d, "margin_p1.csv"));
            testCase.verifyError(@() check_workbook_against_plan_rev1([], T, testCase.gmf, d), "retune:workbook");
        end
    end
end

function v = a_today(T)
v = round(T.i_n_current_db(T.tx_serial == "A1" & T.rx_serial == "N1"), 9);
end

function t = typ(s)
t = repmat("ASR", size(s));
t(startsWith(s, "N")) = "WX";
end
