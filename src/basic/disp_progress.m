function disp_progress(app,label1)
%disp_progress Show the current step in the app or the Command Window.
%   With no app (a double, such as [] or NaN), the message prints in the
%   Command Window. With an app, it replaces the text in app.TextArea. Does
%   nothing when the text box was deleted.
%
%   Inputs:
%     app     app handle with a TextArea text area, or a double
%     label1  the message
%
%   See also disp_progress_in_parfor, disp_TextArea_PastText

arguments
    app    % app handle or a double; not checked
    label1    % the message; not checked, so that a message never stops a run
end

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