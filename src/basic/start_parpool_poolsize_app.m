function [poolobj,cores]=start_parpool_poolsize_app(app,parallel_flag,workers)
%start_parpool_poolsize_app Return the open parallel pool, or open one.
%   An open pool is used as it is, even when its size isn't the one requested.
%   A pool that this function opens closes after 120 minutes without work.
%
%   Inputs:
%     app            app handle or a double; not used
%     parallel_flag  1 to use a pool, 0 to run without one
%     workers        number of workers for a new pool; not used when
%                    parallel_flag is 0 or a pool is open
%
%   Outputs:
%     poolobj  the pool, or an empty double when parallel_flag is 0
%     cores    number of workers in the pool, or 1 when parallel_flag is 0
    
arguments
    app %#ok<INUSA> not used; kept so that every helper is called the same way
    parallel_flag (1,1) {mustBeNumericOrLogical, mustBeMember(parallel_flag, [0 1])}
    workers {mustBePoolSize(workers, parallel_flag)} = []    % checked only when parallel_flag is 1
end

 if parallel_flag==1
     poolobj=gcp('nocreate');
     if isempty(poolobj)
         %poolobj=parpool(workers);
         poolobj=parpool(workers,'IdleTimeout',120);
     end
     cores=poolobj.NumWorkers
 else
     poolobj=NaN(1);
     poolobj=poolobj(~isnan(poolobj))
     cores=1
 end

end

function mustBePoolSize(workers, parallel_flag)
% A pool size is a whole number of workers, 1 or more. Built-ins considered:
% mustBePositive and mustBeInteger, which also check it in a serial run.
if isequal(parallel_flag, 0) || isequal(parallel_flag, false)
    return
end
if ~(isnumeric(workers) && isscalar(workers) && isreal(workers) && isfinite(workers) && workers >= 1 && workers == round(workers))
    error('start_parpool_poolsize_app:workers', 'workers must be a whole number, 1 or more, when parallel_flag is 1.');
end
end
