function disp_progress_in_parfor(app,label1,parallel_flag)
%disp_progress_in_parfor Show the current step, except when the loop runs on workers.
%   Parallel workers can't reach the app's text box, so the function does
%   nothing when parallel_flag is 1. Otherwise it does what disp_progress does.
%
%   Inputs:
%     app            app handle with a TextArea text area, or a double
%     label1         the message
%     parallel_flag  0 serial (show the message), 1 parallel (show nothing)
%
%   See also disp_progress

arguments
    app    % app handle or a double; not checked
    label1    % the message; not checked, so that a message never stops a run
    parallel_flag (1,1) {mustBeNumericOrLogical, mustBeMember(parallel_flag, [0 1])}
end

if parallel_flag==0
    if isa(app,'double')
        label1
        %pause(0.01)
    else
        if isvalid(app.TextArea)
            % Text box exists
            app.TextArea.Value={label1};
            pause(0.01)
        else
            % Text box does not exist
        end
    end
end

end