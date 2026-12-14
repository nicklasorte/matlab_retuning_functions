classdef test_retune_head_commit_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_HEAD_COMMIT_REV1 Checked-out commit read from .git files,
    %   without git: a branch (loose or packed ref), a detached HEAD, and a
    %   folder that isn't a repo. Made-up repo files.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Static)
        function g = make_git(root)
            g = fullfile(root, ".git");
            mkdir(fullfile(g, "refs", "heads"));
        end
    end

    methods (Test)
        function looseBranchRef(testCase)
            root = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            g = testCase.make_git(root);
            writelines("ref: refs/heads/pin_abc1234", fullfile(g, "HEAD"));
            writelines("abc1234def5678abc1234def5678abc1234def56", fullfile(g, "refs", "heads", "pin_abc1234"));
            testCase.verifyEqual(retune_head_commit_rev1(root), "abc1234def5678abc1234def5678abc1234def56");
        end

        function packedRef(testCase)
            % A branch only in packed-refs (no loose file).
            root = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            g = testCase.make_git(root);
            writelines("ref: refs/heads/main", fullfile(g, "HEAD"));
            writelines(["# pack-refs with: peeled fully-peeled sorted"
                "1111111111111111111111111111111111111111 refs/heads/other"
                "08081e4aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa refs/heads/main"], fullfile(g, "packed-refs"));
            testCase.verifyEqual(retune_head_commit_rev1(root), "08081e4aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
        end

        function detachedHead(testCase)
            root = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            g = testCase.make_git(root);
            writelines("f00dbabe00000000000000000000000000000000", fullfile(g, "HEAD"));
            testCase.verifyEqual(retune_head_commit_rev1(root), "f00dbabe00000000000000000000000000000000");
        end

        function notARepoOrUnreadable(testCase)
            % No .git folder, or a ref that can't be resolved: "" (the
            % caller then falls back to gitrepo).
            root = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.verifyEqual(retune_head_commit_rev1(root), "");
            g = testCase.make_git(root);
            writelines("ref: refs/heads/missing", fullfile(g, "HEAD"));
            testCase.verifyEqual(retune_head_commit_rev1(root), "");
        end
    end
end
