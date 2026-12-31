function [label, types] = split_histogram_group_rev1(app, text)
%split_histogram_group_rev1  Read a histogram group, "label=type|type".
%
%   [label, types] = split_histogram_group_rev1(app, text) returns the
%   group's name and its radar types (1-by-n string).
%
%   Errors: retune:runHistogram (not one "=", a blank label or type).
%
%   Built-ins: split, strtrim.
arguments
    app %#ok<INUSA> headless-first signature
    text (1, 1) string
end
p = strtrim(split(text, "="));
if numel(p) == 2, types = strtrim(split(p(2), "|"))'; else, types = ""; end
if numel(p) ~= 2 || p(1) == "" || any(types == "")
    error("retune:runHistogram", "A histogram group must be label=type|type (got %s).", text);
end
label = p(1);
end
