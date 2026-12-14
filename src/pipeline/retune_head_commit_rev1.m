function c = retune_head_commit_rev1(folder)
%retune_head_commit_rev1  The commit a repo has checked out, read from its .git files (no git, no gitrepo).
%
%   c = retune_head_commit_rev1(folder) reads <folder>/.git/HEAD: a commit
%   (detached HEAD), or a branch whose commit is in .git/refs/heads or
%   .git/packed-refs. Returns the full commit, or "" when folder isn't a
%   repo or the ref can't be resolved (the caller then uses gitrepo).
%   Opening a repo with gitrepo takes seconds on a network drive; this takes
%   milliseconds.
%
%   Built-ins: fileread, regexp, strtrim. Git isn't run through system().

arguments
    folder (1, 1) string
end

c = "";
g = fullfile(folder, ".git");
head_file = fullfile(g, "HEAD");
if ~isfile(head_file)
    return
end
head = strtrim(string(fileread(head_file)));
if ~startsWith(head, "ref:")
    if ~isempty(regexp(head, "^[0-9a-f]{40}$", "once"))
        c = head;
    end
    return
end
ref = strtrim(extractAfter(head, "ref:"));
loose = fullfile(g, ref);
if isfile(loose)
    v = strtrim(string(fileread(loose)));
    if ~isempty(regexp(v, "^[0-9a-f]{40}$", "once"))
        c = v;
    end
    return
end
packed = fullfile(g, "packed-refs");
if isfile(packed)
    tok = regexp(fileread(packed), "(?m)^([0-9a-f]{40}) " + regexptranslate("escape", ref) + "\s*$", "tokens", "once");
    if ~isempty(tok)
        c = string(tok{1});
    end
end
end
