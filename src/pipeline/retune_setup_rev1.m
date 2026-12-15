function deps = retune_setup_rev1(app, ext_root, deps_csv)
%retune_setup_rev1  Download the pipeline's dependency repos at their pinned commits and add them to the path.
%
%   deps = retune_setup_rev1(app, ext_root, deps_csv) reads the dependency
%   list (read_dependencies_rev1: name, url, ref, paths). A repo already at
%   its pinned commit is used as it is: the commit is read from its .git
%   files (retune_head_commit_rev1), which is fast on a network drive.
%   Only a missing repo is cloned, and only a repo at another commit is
%   opened with gitrepo and moved to the pin (a local pin_<ref> branch).
%   Each repo's listed folders (";" between them) go on the path. Returns
%   the list with a commit column.
%
%   Errors: retune:dependency (uncommitted changes in a repo that must
%   move, or a repo not at its pin after the move).
%
%   Where fetch fails (an existing copy on some network drives), the copy
%   is moved aside and downloaded again (retune_fetch_or_reclone_rev1).
%
%   Built-ins: gitclone, gitrepo, createBranch, switchBranch, fetch. Git is
%   never run through system().

arguments
    app
    ext_root (1, 1) string
    deps_csv (1, 1) string
end

if isdeployed
    deps = table();
    return
end
deps = read_dependencies_rev1(app, deps_csv);
if ~isfolder(ext_root)
    mkdir(ext_root);
end
deps.commit = strings(height(deps), 1);
for k = 1:height(deps)    % one repo at a time; built-ins considered: gitclone and gitrepo do each step
    folder = fullfile(ext_root, deps.name(k));
    ref = deps.ref(k);
    head = retune_head_commit_rev1(folder);
    if head ~= "" && startsWith(head, ref)
        deps.commit(k) = extractBefore(head, 8);    % already at the pin: no gitrepo
        for p = split(deps.paths(k), ";")'
            addpath(fullfile(folder, p));
        end
        continue
    end
    retune_say_rev1(app, "Updating " + deps.name(k) + " to " + ref);
    if ~isfolder(fullfile(folder, ".git"))
        retune_say_rev1(app, "Downloading " + deps.name(k));
        r = clone_with_retry(deps.url(k), folder);
    else
        r = gitrepo(folder);
    end
    if ~startsWith(r.LastCommit.ID, ref)
        if ~isempty(r.ModifiedFiles)
            error("retune:dependency", "%s has uncommitted changes; can't move it to %s.", folder, ref);
        end
        pin = "pin_" + ref;
        try
            switchBranch(r, pin);
        catch
            try
                createBranch(r, pin, StartPoint=ref);
            catch
                r = retune_fetch_or_reclone_rev1(app, r, deps.url(k), folder);   % a fresh clone where fetch fails
                createBranch(r, pin, StartPoint=ref);
            end
            switchBranch(r, pin);
        end
        r = gitrepo(folder);
    end
    if ~startsWith(r.LastCommit.ID, ref)
        error("retune:dependency", "%s is at %s, not the pinned %s.", deps.name(k), extractBefore(r.LastCommit.ID, 8), ref);
    end
    deps.commit(k) = extractBefore(r.LastCommit.ID, 8);
    for p = split(deps.paths(k), ";")'
        addpath(fullfile(folder, p));
    end
end
end

function r = clone_with_retry(url, folder)
n_try = 3;
for t = 1:n_try    % bounded retries
    try
        r = gitclone(url, folder);
        return
    catch e
        if isfolder(folder)
            rmdir(folder, "s");
        end
        if t == n_try
            rethrow(e);
        end
        pause(5 * t);
    end
end
end
