function retune_app_rev1(varargin)
%retune_app_rev1  Server app for the retuning pipeline: a window, or a command line with no window.
%
%   A run is one rev folder, named rev<N>, that holds gmf_rev<N>.xlsx (the
%   GMF pull) and inputs_rev<N>.xlsx (the inputs workbook). Everything the
%   run writes goes in the rev folder, the path loss and gain caches
%   (retune_cache) included; a rerun skips every stage whose inputs didn't
%   change. Only terrain tiles go elsewhere (the machine-wide cache below).
%
%   Window: run the app with no arguments. Pick the rev folder, set states
%   and workers, and press Run. Progress shows in the log.
%
%   Command line (no window), every argument as text:
%     retune_app <rev_folder> <states> <workers>
%   states is "all" or two-letter states separated by commas ("CA,NV");
%   workers is the parallel pool size (0 runs without a pool).
%
%   The compiled app holds every code repo; it downloads terrain only. Terrain
%   tiles go to the matlab_itm cache (MATLAB_ITM_CACHE, or
%   C:\propagation_cache\matlab_itm on Windows).
%
%   Built-ins: uifigure, uigridlayout, uieditfield, uispinner, uibutton,
%   uitextarea, uigetdir, uiwait.

arguments (Repeating)
    varargin    % nothing, or the rev folder, states and workers; retune_app_run_rev1 checks them
end

if nargin > 0
    if nargin ~= 3
        error("retune:appArgs", "Usage: retune_app <rev_folder> <states> <workers>");
    end
    a = string(varargin);
    s = struct(rev_folder=a(1), states=a(2), workers=str2double(a(3)));
    retune_app_run_rev1([], s);
    return
end

fig = uifigure(Name="Retuning pipeline (rev1)", Position=[100 100 820 600]);
g = uigridlayout(fig, [7 3]);
g.ColumnWidth = {150, "1x", 90};
g.RowHeight = {28, 22, 28, 28, 34, "1x", 22};
app = struct();
[app.rev_folder, ~] = file_row(g, 1, "Rev folder", @() pick_folder(fig));
app.found = uilabel(g, Text="Pick a folder named rev<N> that holds gmf_rev<N>.xlsx and inputs_rev<N>.xlsx");
app.found.Layout.Row = 2;
app.found.Layout.Column = [2 3];
app.rev_folder.ValueChangedFcn = @(src, ~) show_found(app.found, src.Value);
label(g, 3, "States");
app.states = uieditfield(g, "text", Value="all", Tooltip="all, or two-letter states separated by commas (CA,NV)");
app.states.Layout.Row = 3;
app.states.Layout.Column = 2;
label(g, 4, "Workers");
app.workers = uispinner(g, Limits=[0 Inf], Value=4, RoundFractionalValues="on", Tooltip="Parallel pool size; 0 for none");
app.workers.Layout.Row = 4;
app.workers.Layout.Column = 2;
app.run = uibutton(g, Text="Run", FontWeight="bold");
app.run.Layout.Row = 5;
app.run.Layout.Column = 2;
app.log_area = uitextarea(g, Editable="off", FontName="Menlo");
app.log_area.Layout.Row = 6;
app.log_area.Layout.Column = [1 3];
app.status = uilabel(g, Text="DRAFT//PRE-DECISIONAL outputs hold GMF data; keep the rev folders private.");
app.status.Layout.Row = 7;
app.status.Layout.Column = [1 3];
run_button = app.run;    % a handle: setting its callback changes the button itself
run_button.ButtonPushedFcn = @(~, ~) on_run(app);
uiwait(fig);    % keeps a compiled app open until the window closes
end

function on_run(app)
app.run.Enable = "off";
cleanup = onCleanup(@() set_enable(app.run));
s = struct(rev_folder=string(app.rev_folder.Value), states=string(app.states.Value), workers=app.workers.Value);
try
    retune_app_run_rev1(app, s);
    app.status.Text = "Done. Final plan in " + fullfile(s.rev_folder, "step3");
catch e
    retune_say_rev1(app, "ERROR " + e.identifier + ": " + e.message);
    app.status.Text = "Stopped with an error; see the log.";
end
end

function set_enable(b)
if isvalid(b)
    b.Enable = "on";
end
end

function [field, button] = file_row(g, row, text, pick)
label(g, row, text);
field = uieditfield(g, "text");
field.Layout.Row = row;
field.Layout.Column = 2;
button = uibutton(g, Text="Browse");
button.Layout.Row = row;
button.Layout.Column = 3;
button.ButtonPushedFcn = @(~, ~) set_value(field, pick());
end

function set_value(field, v)
if v ~= ""
    field.Value = v;
    if ~isempty(field.ValueChangedFcn)
        field.ValueChangedFcn(field, []);
    end
end
end

function show_found(lbl, folder)
% Check the folder as soon as it's picked, so a wrong name shows before Run.
try
    r = retune_rev_folder_rev1(string(folder));
    lbl.Text = "rev " + r.rev + ": gmf_rev" + r.rev + ".xlsx and inputs_rev" + r.rev + ".xlsx found";
catch e
    lbl.Text = e.message;
end
end

function label(g, row, text)
l = uilabel(g, Text=text);
l.Layout.Row = row;
l.Layout.Column = 1;
end

function v = pick_folder(fig)
p = uigetdir("", "Rev folder (rev<N>)");
figure(fig);
v = "";
if ~isequal(p, 0)
    v = string(p);
end
end
