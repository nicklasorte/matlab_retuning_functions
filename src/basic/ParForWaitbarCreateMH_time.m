function [hWaitbar,hWaitbarMsgQueue]= ParForWaitbarCreateMH_time(Msg,NbrePts)
%ParForWaitbarCreateMH_time Open a waitbar that parfor workers can advance.
%   Opens the waitbar on the client and returns a data queue. Each
%   send(hWaitbarMsgQueue, x) from a worker counts one finished step; the
%   value of x isn't used. The bar shows the elapsed and the remaining time.
%
%   Inputs:
%     Msg      text at the start of the waitbar message
%     NbrePts  number of steps in the loop, 0 or more
%
%   Outputs:
%     hWaitbar          waitbar figure; the caller deletes it after the loop
%     hWaitbarMsgQueue  parallel.pool.DataQueue that the workers send to
%
%   See also ParForWaitbarProgressMH_time

arguments
    Msg {mustBeTextScalar}
    NbrePts (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative}    % steps
end

%%%% Create the Waitbar
hWaitbar = waitbar(0,Msg);
 
%%% Initialize the Fractional Length of the Waitbar 
set(hWaitbar,'UserData',0)

%%%%% Calling the constructor  for a DataQueue to enable sending data from
%%%%% workers back to the client in a parallel pool
hWaitbarMsgQueue = parallel.pool.DataQueue;

start_time=clock;  % Record the current time

%%%%% Define a function to call when new data is received
hWaitbarMsgQueue.afterEach(@(x)ParForWaitbarProgressMH_time(hWaitbar,NbrePts,Msg,start_time));

end