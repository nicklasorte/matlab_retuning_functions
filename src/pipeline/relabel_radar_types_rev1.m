function n = relabel_radar_types_rev1(app, records_csv, equip_map_csv, from_types, to_types)
%relabel_radar_types_rev1  Model step 1 records of some radar types as other types (replacement scenario).
%
%   n = relabel_radar_types_rev1(app, records_csv, equip_map_csv,
%   from_types, to_types) rewrites the step 1 record CSV so that every
%   record whose radar_type is from_types(k) gets radar_type to_types(k),
%   and adds a gmf_radar_type column with the type the GMF gave. The link
%   budget, gain, and plan steps then treat those records as the new type
%   (for example, the radar that replaces them). Every other column is
%   kept as written: the file is read and written as text. n is the number
%   of records relabeled. Empty lists leave the file unchanged.
%
%   Every type must be in the equipment map (the link budget loads only
%   mapped types). A type can't be both a source and a target, and a file
%   that already has gmf_radar_type isn't relabeled again.
%
%   Errors: retune:replaceTypes.
%
%   Built-ins: detectImportOptions, setvartype, readtable, writetable,
%   ismember.

arguments
    app
    records_csv (1, 1) string
    equip_map_csv (1, 1) string
    from_types (:, 1) string
    to_types (:, 1) string
end

if numel(from_types) ~= numel(to_types)
    error("retune:replaceTypes", "Give one replacement type for each radar type.");
end
n = 0;
if isempty(from_types)
    return
end
map = read_text_table(equip_map_csv);
known = map.radar_type;
bad = setdiff([from_types; to_types], known);
if ~isempty(bad)
    error("retune:replaceTypes", "Not in the equipment map: %s.", strjoin(bad, ", "));
end
if numel(unique(from_types)) < numel(from_types) || any(ismember(from_types, to_types))
    error("retune:replaceTypes", "Each type is replaced once, and a replaced type can't be a replacement.");
end

T = read_text_table(records_csv);
if ismember("gmf_radar_type", T.Properties.VariableNames)
    error("retune:replaceTypes", "%s already has gmf_radar_type (relabeled before).", records_csv);
end
T.gmf_radar_type = T.radar_type;
[hit, k] = ismember(T.radar_type, from_types);
T.radar_type(hit) = to_types(k(hit));
n = nnz(hit);
writetable(T, records_csv, QuoteStrings="minimal");
retune_say_rev1(app, sprintf("Step 1: %d records modeled as their replacement type (%s)", n, ...
    strjoin(from_types + "=" + to_types, ", ")));
end

function T = read_text_table(file)
% Every column as text, so serials and frequencies come back as written.
opts = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve", TextType="string");
opts.VariableNamesLine = 1;
opts.DataLines = [2 Inf];
opts = setvartype(opts, opts.VariableNames, "string");
T = readtable(file, opts);
if ~ismember("radar_type", T.Properties.VariableNames)
    error("retune:replaceTypes", "%s has no radar_type column.", file);
end
end
