classdef test_retune_setup_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_SETUP_REV1 Dependency repos at their pinned commits go on
    %   the path; a repo at another commit moves to the pin; uncommitted
    %   changes stop it. Made-up repos in a temporary folder (no download:
    %   the network path, clone_with_retry, isn't tested here).

    properties
        root
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            testCase.root = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            old = path;
            testCase.addTeardown(@path, old);    % retune_setup_rev1 calls addpath
        end
    end

    methods (Static)
        function f = deps_csv(root, rows)
            f = fullfile(root, "deps.csv");
            writelines(["name,url,ref,paths,purpose"; rows], f);
        end
    end

    methods (Test)
        function repoAtPinGoesOnThePath(testCase)
            % Repo "fake_a" with a detached HEAD at abc1234...; pin abc1234;
            % paths "src;tests". By hand: commit "abc1234", both folders on
            % the path, and no git call (the folder isn't a real repo, so
            % gitrepo would fail).
            ext = fullfile(testCase.root, "ext");
            testCase.fatalAssertTrue(startsWith(ext, testCase.root + filesep));    % guard: setup works only inside the temporary folder
            a = fullfile(ext, "fake_a");
            mkdir(fullfile(a, ".git")); mkdir(fullfile(a, "src")); mkdir(fullfile(a, "tests"));
            writelines("abc1234" + join(repmat("0", 1, 33), ""), fullfile(a, ".git", "HEAD"));
            f = test_retune_setup_rev1.deps_csv(testCase.root, "fake_a,https://example.invalid/a.git,abc1234,src;tests,made up");
            deps = retune_setup_rev1([], ext, f);
            testCase.verifyEqual(deps.commit, "abc1234");                        % first 7 characters of HEAD
            p = string(split(path, pathsep));
            testCase.verifyTrue(any(p == string(fullfile(a, "src"))));
            testCase.verifyTrue(any(p == string(fullfile(a, "tests"))));
        end

        function repoAtAnotherCommitMovesToThePin(testCase)
            % A real repo with commits c1 then c2 (HEAD c2); pin c1. By hand:
            % it moves to branch pin_<c1>, and the commit column is c1.
            ext = fullfile(testCase.root, "ext");
            testCase.fatalAssertTrue(startsWith(ext, testCase.root + filesep));    % guard: setup works only inside the temporary folder
            [c1, c2] = test_retune_setup_rev1.two_commit_repo(fullfile(ext, "repo_b"));
            testCase.assertNotEqual(c1, c2);
            ref = extractBefore(c1, 8);
            f = test_retune_setup_rev1.deps_csv(testCase.root, "repo_b,https://example.invalid/b.git," + ref + ",.,made up");
            deps = retune_setup_rev1([], ext, f);
            testCase.verifyEqual(deps.commit, ref);
            r = gitrepo(fullfile(ext, "repo_b"));
            testCase.verifyEqual(string(r.LastCommit.ID), c1);
            testCase.verifyEqual(string(r.CurrentBranch.Name), "pin_" + ref);
        end

        function uncommittedChangesStop(testCase)
            % Same repo, with an uncommitted edit: it can't move.
            ext = fullfile(testCase.root, "ext");
            testCase.fatalAssertTrue(startsWith(ext, testCase.root + filesep));    % guard: setup works only inside the temporary folder
            folder = fullfile(ext, "repo_c");
            c1 = test_retune_setup_rev1.two_commit_repo(folder);
            writelines("edited", fullfile(folder, "f.txt"));
            f = test_retune_setup_rev1.deps_csv(testCase.root, "repo_c,https://example.invalid/c.git," + extractBefore(c1, 8) + ",.,made up");
            testCase.verifyError(@() retune_setup_rev1([], ext, f), "retune:dependency");
        end
    end

    methods (Static)
        function [c1, c2] = two_commit_repo(folder)
            mkdir(folder);
            r = gitinit(folder);
            writelines("one", fullfile(folder, "f.txt"));
            add(r, fullfile(folder, "f.txt"));
            k1 = commit(r, Message="one");
            writelines("two", fullfile(folder, "f.txt"));
            add(r, fullfile(folder, "f.txt"));
            k2 = commit(r, Message="two");
            c1 = string(k1.ID);
            c2 = string(k2.ID);
        end
    end
end
