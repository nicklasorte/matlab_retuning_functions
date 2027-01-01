function disp_TextArea_PastText(app,label1)
%disp_TextArea_PastText Add a message to the app's message history, newest first.
%   With no app (a double, such as [] or NaN), the message prints in the
%   Command Window. With an app, it goes to the top of app.TextArea_PastText,
%   which keeps the newest 15 messages. Blank lines are dropped. Does nothing
%   when the text box was deleted.
%
%   Inputs:
%     app     app handle with a TextArea_PastText text area, or a double
%     label1  the message
%
%   See also disp_progress
   
arguments
    app    % app handle or a double; not checked
    label1    % the message; not checked, so that a message never stops a run
end

    if isa(app,'double')
        label1
        %pause(0.01)
    else
        if isvalid(app.TextArea_PastText)
            % Text box exists
            previous_text=app.TextArea_PastText.Value;
            previous_text=previous_text(~cellfun(@isempty, previous_text));
            full_text=flipud(vertcat(flipud(previous_text),{label1}));
            if length(full_text)>15
                app.TextArea_PastText.Value=full_text(1:15);
                full_text(1:15)
            else
                app.TextArea_PastText.Value=full_text;
                full_text
            end
            pause(0.01)
        else
            % Text box does not exist
        end
    end
end