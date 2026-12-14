function retune_say_rev1(app, msg)
%retune_say_rev1  Print a time-stamped progress line, or send it to the app.
%
%   Built-ins: datetime, disp. An app shows it with disp_progress.

arguments
    app
    msg (1, 1) string
end

line = string(datetime("now", Format="HH:mm:ss")) + "  " + msg;
if isempty(app)
    disp(line);
else
    disp_progress(app, line);
end
end
