function retune_say_rev1(app, msg)
%retune_say_rev1  Print a time-stamped progress line, and show it in the app's log when there is one.
%
%   retune_say_rev1(app, msg) prints the line. When app has a log_area (a
%   uitextarea, as in retune_app_rev1), the line is also added there.
%
%   Built-ins: datetime, disp, drawnow.

arguments
    app
    msg (1, 1) string
end

line = string(datetime("now", Format="HH:mm:ss")) + "  " + msg;
disp(line);
if ~isempty(app) && (isstruct(app) || isobject(app)) && isfield_or_prop(app, "log_area") && isvalid(app.log_area)
    app.log_area.Value = [string(app.log_area.Value); line];
    scroll(app.log_area, "bottom");
    drawnow limitrate
end
end

function tf = isfield_or_prop(x, name)
tf = (isstruct(x) && isfield(x, name)) || (isobject(x) && isprop(x, name));
end
