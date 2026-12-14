function run_script_rev1(app, script, vars)
%run_script_rev1  Run a step script with some of its inputs set.
%
%   run_script_rev1(app, script, vars) creates each field of vars as a
%   variable, then runs the script (by name, on the path) in this
%   function's workspace. The step scripts keep their default for any
%   input that isn't set (if ~exist("x", "var"), x = ...; end).
%
%   Built-ins considered: run() switches to the script's folder, and some
%   scripts expect the repo root as the current folder, so the script is
%   called by name; assignin creates the variables.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    script (1, 1) string
    vars (1, 1) struct = struct()
end

names__ = fieldnames(vars);
for k__ = 1:numel(names__)
    set_var(names__{k__}, vars.(names__{k__}));
end
script__ = script;
clear names__ k__ vars script
eval(script__);
end

function set_var(name, value)
assignin("caller", name, value);
end
