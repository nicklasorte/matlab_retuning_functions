function r = retune_fetch_or_reclone_rev1(app, r, url, folder)
%retune_fetch_or_reclone_rev1  Fetch a repo, or download it again where fetch fails.
%   r = retune_fetch_or_reclone_rev1(app, r, url, folder) fetches the repo
%   r (in folder) from its origin. Where fetch fails, as it does in an
%   existing copy on some network drives while a fresh clone works, the
%   copy is moved to <folder>_stale_<time> (kept, not deleted) and url is
%   cloned into folder again, with up to 3 tries. Returns the repo.
%
%   Built-ins: fetch, gitclone, movefile (a folder rename on one drive).
%   Git is never run through system().
arguments
    app
    r
    url (1, 1) string
    folder (1, 1) string
end
try
    fetch(r);
    return
catch fetch_err
end
stale = folder + "_stale_" + string(datetime("now", Format="yyyyMMdd_HHmmss"));
retune_say_rev1(app, "Fetch failed in " + folder + " (" + fetch_err.message + "); moving it to " + stale + ...
    " and downloading again");
clear r                                   % release the repo before moving its folder
movefile(folder, stale);
n_try = 3;
for t = 1:n_try    % bounded retries
    try
        r = gitclone(url, folder);
        return
    catch clone_err
        if isfolder(folder)
            rmdir(folder, "s");
        end
        if t == n_try
            error("retune:dependency", "Downloading %s into %s failed after fetch failed: %s", url, folder, clone_err.message);
        end
        pause(5 * t);
    end
end
end
