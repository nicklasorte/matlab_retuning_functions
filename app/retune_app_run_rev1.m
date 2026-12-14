function result = retune_app_run_rev1(app, s)
%retune_app_run_rev1  Run the pipeline with the app's settings: check them, start the pool, run, log.
%
%   result = retune_app_run_rev1(app, s) takes s.gmf_xlsx, s.inputs_xlsx,
%   s.work_folder, s.rev, s.states ("all" or "CA,NV"), and s.workers
%   (parallel pool size; 0 for none). It writes a run log to
%   <work_folder>/data/rev<rev>/app_log_<time>.txt and calls
%   retune_pipeline_rev1. The window and the command line both call it;
%   it also runs headless (app = []) for tests.
%
%   Errors: retune:appSettings (a missing file or folder, a bad rev,
%   states, or workers value), and any pipeline error.
%
%   Built-ins: isfile, isfolder, gcp, parpool, diary.

arguments
    app
    s (1, 1) struct
end

if ~isfile(s.gmf_xlsx)
    error("retune:appSettings", "GMF file not found: %s", s.gmf_xlsx);
end
if ~isfile(s.inputs_xlsx)
    error("retune:appSettings", "Inputs workbook not found: %s", s.inputs_xlsx);
end
if strlength(s.work_folder) == 0
    error("retune:appSettings", "Choose a work folder.");
end
if ~isfolder(s.work_folder)
    mkdir(s.work_folder);
end
if ~(isscalar(s.rev) && s.rev >= 1 && s.rev == round(s.rev))
    error("retune:appSettings", "rev must be a whole number of 1 or more.");
end
if ~(isscalar(s.workers) && s.workers >= 0 && s.workers == round(s.workers))
    error("retune:appSettings", "workers must be a whole number of 0 or more.");
end
states = parse_states(s.states);

log_dir = fullfile(s.work_folder, "data", "rev" + s.rev);
if ~isfolder(log_dir)
    mkdir(log_dir);
end
diary(fullfile(log_dir, "app_log_" + string(datetime("now", Format="yyyyMMdd_HHmmss")) + ".txt"));
stop_diary = onCleanup(@() diary("off"));
retune_say_rev1(app, "Retuning pipeline: rev " + s.rev + ", states " + strjoin(states, ",") + ", " + s.workers + " workers");

use_pool = s.workers > 0;
if use_pool
    p = gcp("nocreate");
    if isempty(p) || p.NumWorkers ~= s.workers
        delete(p);
        retune_say_rev1(app, "Starting a pool of " + s.workers + " workers");
        parpool("Processes", s.workers);
    end
end
result = retune_pipeline_rev1(app, gmf_xlsx=s.gmf_xlsx, inputs_xlsx=s.inputs_xlsx, rev=s.rev, states=states, ...
    work_root=s.work_folder, use_pool=use_pool);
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
states = upper(strtrim(split(text, [",", " ", ";"])))';
states = states(states ~= "");
if isempty(states) || any(~matches(states, lettersPattern(2)))
    error("retune:appSettings", "states must be all, or two-letter states separated by commas; got %s.", text);
end
end
