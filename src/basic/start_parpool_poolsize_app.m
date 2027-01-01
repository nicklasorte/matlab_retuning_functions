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