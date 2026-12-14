function retune_app_rev1(varargin)
%retune_app_rev1  Server app for the retuning pipeline: a window, or a command line with no window.
%
%   Window: run the app with no arguments. Pick the GMF Excel file, the
%   inputs workbook, and a work folder; set rev, states, and workers; press
%   Run. Progress shows in the log.
%
%   Command line (no window), every argument as text:
%     retune_app <gmf_xlsx> <inputs_xlsx> <work_folder> <rev> <states> <workers>
%   states is "all" or two-letter states separated by commas ("CA,NV");
%   workers is the parallel pool size (0 runs without a pool).
%
%   The compiled app holds every code repo; it downloads terrain only. The
%   work folder gets the outputs (data/rev<rev>/) and the path loss and gain
%   caches, so a rerun skips every stage whose inputs didn't change. Terrain
%   tiles go to the matlab_itm cache (MATLAB_ITM_CACHE, or
%   C:\propagation_cache\matlab_itm on Windows).
%
%   Built-ins: uifigure, uigridlayout, uieditfield, uispinner, uibutton,
%   uitextarea, uigetfile, uigetdir, uiwait.

if nargin > 0
    if nargin ~= 6
        error("retune:appArgs", "Usage: retune_app <gmf_xlsx> <inputs_xlsx> <work_folder> <rev> <states> <workers>");
    end
    a = string(varargin);
    s = struct(gmf_xlsx=a(1), inputs_xlsx=a(2), work_folder=a(3), rev=str2double(a(4)), states=a(5), ...
        workers=str2double(a(6)));
    retune_app_run_rev1([], s);
    return
end

fig = uifigure(Name="Retuning pipeline (rev1)", Position=[100 100 820 620]);
g = uigridlayout(fig, [9 3]);
g.ColumnWidth = {150, "1x", 90};
g.RowHeight = {28, 28, 28, 28, 28, 28, 34, "1x", 22};
app = struct();
[app.gmf, ~] = file_row(g, 1, "GMF Excel file", @() pick_file(fig, "*.xlsx", "GMF Excel file"));
[app.inputs, ~] = file_row(g, 2, "Inputs workbook", @() pick_file(fig, "*.xlsx", "Inputs workbook"));
[app.work, ~] = file_row(g, 3, "Work folder", @() pick_folder(fig));
label(g, 4, "Rev");
app.rev = uispinner(g, Limits=[1 Inf], Value=1, RoundFractionalValues="on");
app.rev.Layout.Row = 4;
app.rev.Layout.Column = 2;
label(g, 5, "States");
app.states = uieditfield(g, "text", Value="all", Tooltip="all, or two-letter states separated by commas (CA,NV)");
app.states.Layout.Row = 5;
app.states.Layout.Column = 2;
label(g, 6, "Workers");
app.workers = uispinner(g, Limits=[0 Inf], Value=4, RoundFractionalValues="on", Tooltip="Parallel pool size; 0 for none");
app.workers.Layout.Row = 6;
app.workers.Layout.Column = 2;
app.run = uibutton(g, Text="Run", FontWeight="bold");
app.run.Layout.Row = 7;
app.run.Layout.Column = 2;
app.log_area = uitextarea(g, Editable="off", FontName="Menlo");
app.log_area.Layout.Row = 8;
app.log_area.Layout.Column = [1 3];
app.status = uilabel(g, Text="DRAFT//PRE-DECISIONAL outputs hold GMF data; keep the work folder private.");
app.status.Layout.Row = 9;
app.status.Layout.Column = [1 3];
run_button = app.run;    % a handle: setting its callback changes the button itself
run_button.ButtonPushedFcn = @(~, ~) on_run(app);
uiwait(fig);    % keeps a compiled app open until the window closes
end

function on_run(app)
app.run.Enable = "off";
cleanup = onCleanup(@() set_enable(app.run));
s = struct(gmf_xlsx=string(app.gmf.Value), inputs_xlsx=string(app.inputs.Value), work_folder=string(app.work.Value), ...
    rev=app.rev.Value, states=string(app.states.Value), workers=app.workers.Value);
try
    retune_app_run_rev1(app, s);
    app.status.Text = "Done. Final plan in " + fullfile(s.work_folder, "data", "rev" + s.rev, "step3");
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
end
end

function label(g, row, text)
l = uilabel(g, Text=text);
l.Layout.Row = row;
l.Layout.Column = 1;
end

function v = pick_file(fig, filter, title_text)
[f, p] = uigetfile(filter, title_text);
figure(fig);
v = "";
if ~isequal(f, 0)
    v = string(fullfile(p, f));
end
end

function v = pick_folder(fig)
p = uigetdir("", "Work folder");
figure(fig);
v = "";
if ~isequal(p, 0)
    v = string(p);
end
end
