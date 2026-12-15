classdef test_retune_fetch_or_reclone_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_FETCH_OR_RECLONE_REV1 A copy that can't fetch (a network
    %   drive) is moved aside and downloaded again, so the newer commit is
    %   there. Made-up local repos stand in for GitHub.

    properties
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            testCase.folder = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function [src, c1] = make_source(testCase)
            % A source repo with one commit, c1.
            src = fullfile(testCase.folder, "source");
            mkdir(src);
            r = gitinit(src);
            writelines("one", fullfile(src, "a.txt"));
            add(r, fullfile(src, "a.txt"));
            c1 = commit(r, Message="one").ID;
        end

        function c2 = add_commit(~, src)
            % A second commit, c2, in the source repo.
            r = gitrepo(src);
            writelines("two", fullfile(src, "a.txt"));
            add(r, fullfile(src, "a.txt"));
            c2 = commit(r, Message="two").ID;
        end
    end

    methods (Test)
        function fetchWorksNoReclone(testCase)
            % Origin reachable: fetch brings c2, the folder stays, no stale copy.
            [src, ~] = testCase.make_source();
            dst = fullfile(testCase.folder, "copy");
            r = gitclone(src, dst);
            c2 = testCase.add_commit(src);
            r = retune_fetch_or_reclone_rev1([], r, src, dst);
            testCase.verifyEmpty(dir(fullfile(testCase.folder, "copy_stale_*")));
            testCase.verifyWarningFree(@() createBranch(r, "pin_c2", StartPoint=c2));   % c2 is known after the fetch
        end

        function fetchFailsReclones(testCase)
            % The copy's origin is gone (fetch fails) but url works:
            % the copy moves to copy_stale_<time> and a fresh clone has c2.
            [src, ~] = testCase.make_source();
            dst = fullfile(testCase.folder, "copy");
            gitclone(src, dst);
            c2 = testCase.add_commit(src);
            moved = fullfile(testCase.folder, "source_moved");
            movefile(src, moved);                       % the copy's origin URL now fails
            r = retune_fetch_or_reclone_rev1([], gitrepo(dst), moved, dst);
            testCase.verifyEqual(numel(dir(fullfile(testCase.folder, "copy_stale_*"))), 1);
            testCase.verifyEqual(string(r.LastCommit.ID), string(c2));
        end
    end
end
