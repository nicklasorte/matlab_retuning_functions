classdef test_aggregate_rotation_rev1 < matlab.unittest.TestCase
    %TEST_AGGREGATE_ROTATION_REV1 Aggregate I/N while the receiving antenna turns.
    %   Made-up antennas: 30 dBi within 5 degrees of the beam axis in azimuth
    %   and 0 dBi elsewhere (type "T" has two tilts: 30 dBi at tilt 1, 20 dBi
    %   at tilt 2). On the 0.2 degree grid, 51 of 1,800 azimuths are in the
    %   main beam. base_db is the I/N at 0 dBi of coupling.

    properties
        ant
        opt
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function inputs(testCase)
            testCase.ant = table(["S"; "F"; "T"], {struct(); struct(); struct()}, {0; 0; [1; 2]}, {1; 1; [0.25; 0.75]}, [true; false; false], ...
                VariableNames=["type", "ant", "tilt_deg", "tilt_weight", "in_step"]);
            testCase.opt = {"num_draws", 400, "az_step_deg", 0.2, "level_db", -6, "gain_fn", @hat, "prepare_fn", @(a) a, "draw_fn", @draws};
        end
    end

    methods (Test)
        function inStepAntennasNeverPointAtEachOther(testCase)
            % The receiver points at the interferer 51 of 1,800 azimuths, and
            % the interferer at the receiver another 51, never the same ones.
            L = links("S", "S", -30);
            [R, ~, D] = aggregate_rotation_rev1([], L, testCase.ant, testCase.opt{:});
            testCase.verifySize(D{1}, [1800, 400]);
            testCase.verifyEqual(mean(D{1} > -6, 1), repmat(102/1800, 1, 400), AbsTol=1e-12);   % in every draw
            testCase.verifyEqual(R.max_db, 0, AbsTol=1e-9);
            testCase.verifyEqual(R.share_above, 102/1800, AbsTol=1e-12);
            testCase.verifyEqual(R.sweep_max_median_db, 0, AbsTol=1e-9);
        end

        function independentAntennasSometimesPointAtEachOther(testCase)
            % Either main beam: 1 - (1 - p)^2 with p = 51/1800: 5.59 percent.
            % In 400 draws the interferer points at the receiver in about 11.
            L = links("F", "F", -30);
            R = aggregate_rotation_rev1([], L, testCase.ant, testCase.opt{:});
            p = 51/1800;
            testCase.verifyEqual(R.max_db, 30, AbsTol=1e-9);
            testCase.verifyEqual(R.share_above, 1 - (1 - p)^2, AbsTol=0.02);
            testCase.verifyEqual(R.sweep_max_median_db, 0, AbsTol=1e-9);
        end

        function interferersInDifferentDirectionsDontShareTheMainBeam(testCase)
            % Same bearing: both in the receiver's main beam, 10*log10(2) more.
            % A bearing 90 degrees away: one main beam, one 0 dBi: 0 dB and
            % -30 dB. The in-step interferers can point at the receiver at the
            % same time as each other, so compare at the receiver's own beam.
            L = [links("S", "S", -30); links("S", "S", -30)];
            L.tx_id = [1; 2];
            [~, P] = aggregate_rotation_rev1([], L, testCase.ant, testCase.opt{:});
            testCase.verifyEqual(P.median_db(P.azimuth_deg == 0), 10*log10(2), AbsTol=1e-9);
            L.az_rx_deg(2) = 90;
            [~, P] = aggregate_rotation_rev1([], L, testCase.ant, testCase.opt{:});
            testCase.verifyEqual(P.median_db(P.azimuth_deg == 0), 10*log10(1 + 1e-3), AbsTol=1e-9);
            testCase.verifyEqual(P.median_db(P.azimuth_deg == 90), 10*log10(1 + 1e-3), AbsTol=1e-9);
        end

        function tiltIsDrawnByItsTime(testCase)
            % The receiver is at tilt 1 (30 dBi) a quarter of the time.
            L = links("S", "T", -30);
            [~, P] = aggregate_rotation_rev1([], L, testCase.ant, testCase.opt{:}, level_db=-5);
            testCase.verifyEqual(P.share_above(P.azimuth_deg == 0), 0.25, AbsTol=0.08);
        end

        function onlyTheStrongerOfTwoThatNeverRunTogetherCounts(testCase)
            L = [links("S", "S", -30); links("S", "S", -33)];
            L.tx_id = [1; 2]; L.not_together = ["g"; "g"];
            R = aggregate_rotation_rev1([], L, testCase.ant, testCase.opt{:});
            testCase.verifyEqual(R.max_db, 0, AbsTol=1e-9);
            testCase.verifyEqual(R.n_interferers, 1);
        end

        function eachReceiverStandsAlone(testCase)
            A = links("F", "F", -30); B = links("S", "S", -20); B.rx = 7; B.tx_id = 5;
            R = aggregate_rotation_rev1([], [B; A], testCase.ant, testCase.opt{:});
            Ra = aggregate_rotation_rev1([], A, testCase.ant, testCase.opt{:});
            testCase.verifyEqual(R.rx, [1; 7]);
            testCase.verifyEqual(R(R.rx == 1, :), Ra);
            testCase.verifyEqual(R.max_db(2), 10, AbsTol=1e-9);
        end

        function badInputStops(testCase)
            L = links("S", "S", -30);
            f = @(L) aggregate_rotation_rev1([], L, testCase.ant, testCase.opt{:});
            B = L; B.elev_rx_deg = NaN;
            testCase.verifyError(@() f(B), "retune:aggregateRotation");
            B = L; B.tx_type = "X";
            testCase.verifyError(@() f(B), "retune:aggregateRotation");
            testCase.verifyError(@() f(removevars(L, "base_db")), "retune:aggregateRotation");
        end
    end
end

function L = links(tx, rx, base)
L = table(1, 1, tx, rx, 0, 180, 0, 0, base, "", VariableNames=["rx", "tx_id", "tx_type", "rx_type", "az_rx_deg", "az_tx_deg", ...
    "elev_tx_deg", "elev_rx_deg", "base_db", "not_together"]);
end

function g = hat(~, az_to, el_to, st)
off = abs(mod(az_to - st.mech_az + 180, 360) - 180);
g = (30 - 10*(st.tilt == 2)).*(off <= 5 + 1e-9) + zeros(1, numel(el_to));
end

function u = draws(rx, variable, iterations, id)
u = zeros(numel(id), numel(iterations));
for k = 1:numel(id)
    s = RandStream("mrg32k3a", Seed=1000*rx + 10*id(k) + variable);
    u(k, :) = rand(s, 1, numel(iterations));
end
end
