function result = retune_app_run_rev1(app, s)
%retune_app_run_rev1  Run the pipeline on a rev folder: check it, start the pool, run, log.
%
%   result = retune_app_run_rev1(app, s) takes s.rev_folder, s.states
%   ("all" or "CA,NV"), s.workers (parallel pool size; 0 for none), and
%   optionally s.code_folder (where code repos are downloaded; default
%   <rev folder>/external) and s.cache_folder (path loss and gain caches;
%   default <rev folder>/retune_cache), s.tf_itm_dll (true for path loss
%   from SEADLib's ITM DLL on Windows; false by default), and s.seadlib_dir
%   (the DLL and USGS terrain folder; "C:\USGS"). Caches are keyed by their inputs,
%   so revs can share one cache folder and reuse each other's paths.
%   The rev folder is named rev<N> and holds gmf_rev<N>.xlsx and
%   inputs_rev<N>.xlsx (retune_rev_folder_rev1). Everything the run writes
%   goes in the rev folder: outputs, the path loss and gain caches
%   (retune_cache), downloaded code (external, when not compiled), and a run
%   log (app_log_<time>.txt). Only terrain tiles go to the machine-wide
%   terrain cache. The window and the command
%   line both call it; it also runs headless (app = []) for tests.
%
%   Errors: retune:revFolder, retune:appSettings (a bad states or workers
%   value), and any pipeline error.
%
%   Built-ins: gcp, parpool, diary.

arguments
    app
    s (1, 1) struct
end

r = retune_rev_folder_rev1(s.rev_folder);
if ~(isscalar(s.workers) && s.workers >= 0 && s.workers == round(s.workers))
    error("retune:appSettings", "workers must be a whole number of 0 or more.");
end
states = parse_states(s.states);

diary(fullfile(r.rev_dir, "app_log_" + string(datetime("now", Format="yyyyMMdd_HHmmss")) + ".txt"));
stop_diary = onCleanup(@() diary("off"));
retune_say_rev1(app, "Retuning pipeline: rev " + r.rev + " (" + r.rev_dir + "), states " + strjoin(states, ",") + ...
    ", " + s.workers + " workers");

use_pool = s.workers > 0;
if use_pool
    p = gcp("nocreate");
    if isempty(p) || p.NumWorkers ~= s.workers
        delete(p);
        retune_say_rev1(app, "Starting a pool of " + s.workers + " workers");
        parpool("Processes", s.workers);
    end
end
code_folder = "";
if isfield(s, "code_folder")
    code_folder = string(s.code_folder);
end
cache_dir = r.cache_dir;
if isfield(s, "cache_folder") && strlength(string(s.cache_folder)) > 0
    cache_dir = string(s.cache_folder);
end
tf_itm_dll = false;
if isfield(s, "tf_itm_dll")
    tf_itm_dll = logical(s.tf_itm_dll);
end
seadlib_dir = "C:\USGS";
if isfield(s, "seadlib_dir") && strlength(string(s.seadlib_dir)) > 0
    seadlib_dir = string(s.seadlib_dir);
end
result = retune_pipeline_rev1(app, gmf_xlsx=r.gmf_xlsx, inputs_xlsx=r.inputs_xlsx, rev=r.rev, states=states, ...
    work_root=r.work_root, rev_dir=r.rev_dir, cache_dir=cache_dir, use_pool=use_pool, code_folder=code_folder, ...
    tf_itm_dll=tf_itm_dll, seadlib_dir=seadlib_dir);
for line = result.summary(:)'
    retune_say_rev1(app, line);
end
end

function states = parse_states(text)
text = strtrim(string(text));
if lower(text) == "all"
    states = "all";
    return
end
if lower(text) == "lower48"
    states = retune_lower48_rev1();     % the 48 contiguous states and DC
    return
end
states = upper(strtrim(split(text, [",", " ", ";"])))';
states = states(states ~= "");
if isempty(states) || any(~matches(states, lettersPattern(2)))
    error("retune:appSettings", "states must be all, lower48, or two-letter states separated by commas; got %s.", text);
end
end
