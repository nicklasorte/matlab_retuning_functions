classdef test_group_prctile_rev1 < matlab.unittest.TestCase
    %TEST_GROUP_PRCTILE_REV1 The vectorized group percentile against
    %   prctile. Expected values are worked out by hand in comments.

    methods (TestClassSetup)
        function add_path(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(fileparts(fileparts(mfilename("fullpath"))), "src", "pipeline")));
        end
    end

    methods (Test)
        function handValues(testCase)
            % group 1: 0 0 0 0 0 0 0 0 10 20 (n = 10): 90th at position 9.5
            %   -> (10 + 20)/2 = 15
            % group 2: empty -> NaN
            % group 3: 7 (n = 1) -> 7
            % group 4: 1 2 (n = 2): 90th at 2.3 -> clamped to 2
            g = [ones(10, 1); 3; 4; 4];
            x = [zeros(8, 1); 20; 10; 7; 2; 1];             % unsorted on purpose
            p = group_prctile_rev1(g, x, 4, 90);
            testCase.verifyEqual(p(1), 15);
            testCase.verifyTrue(isnan(p(2)));
            testCase.verifyEqual(p([3 4])', [7 2]);
        end

        function matchesPrctileRandom(testCase)
            rs = RandStream("mrg32k3a", Seed=7);
            g = randi(rs, 12, 5000, 1);
            x = round(100 * rand(rs, 5000, 1)) .* (rand(rs, 5000, 1) > 0.6);   % many ties and zeros
            for pct = [0 10 50 90 99 100]
                p = group_prctile_rev1(g, x, 13, pct);              % group 13 empty
                ref = NaN(13, 1);
                for k = 1:12
                    ref(k) = prctile(x(g == k), pct);
                end
                testCase.verifyEqual(p, ref, sprintf("pct %g", pct), AbsTol=1e-9);
            end
        end

        function badInputs(testCase)
            testCase.verifyError(@() group_prctile_rev1([1; 2], [1; 2; 3], 2, 90), "retune:groupPrctile");
            testCase.verifyError(@() group_prctile_rev1([1; 3], [1; 2], 2, 90), "retune:groupPrctile");
        end
    end
end
