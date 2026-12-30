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
%   from_types(k) can name one variant of a type: "TYPE@TEXT" takes only the
%   records of TYPE whose equip_name holds TEXT (for example,
%   "RADAR-1@(V)2"). It must match at least one record.
%
%   Every type must be in the equipment map (the link budget loads only
%   mapped types). A type can't be both a source and a target, and a file
%   that already has gmf_radar_type isn't relabeled again.
%
%   Errors: retune:replaceTypes.
%
%   Built-ins: detectImportOptions, setvartype, readtable, writetable,
%   ismember, contains.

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
named = contains(from_types, "@");
base = from_types;
base(named) = strtrim(extractBefore(from_types(named), "@"));
name_text = strings(numel(from_types), 1);
name_text(named) = strtrim(extractAfter(from_types(named), "@"));
if any(named & name_text == "")
    error("retune:replaceTypes", "Give the equipment name text after @ in: %s.", strjoin(from_types(named & name_text == ""), ", "));
end
map = read_text_table(equip_map_csv);
known = map.radar_type;
bad = setdiff([base; to_types], known);
if ~isempty(bad)
    error("retune:replaceTypes", "Not in the equipment map: %s.", strjoin(bad, ", "));
end
if numel(unique(from_types)) < numel(from_types) || any(ismember(base, to_types))
    error("retune:replaceTypes", "Each type is replaced once, and a replaced type can't be a replacement.");
end

T = read_text_table(records_csv);
if ismember("gmf_radar_type", T.Properties.VariableNames)
    error("retune:replaceTypes", "%s already has gmf_radar_type (relabeled before).", records_csv);
end
T.gmf_radar_type = T.radar_type;
if any(named) && ~ismember("equip_name", T.Properties.VariableNames)
    error("retune:replaceTypes", "%s has no equip_name column.", records_csv);
end
k = zeros(height(T), 1);                  % the item that takes each record; 0: none
for j = 1:numel(from_types)               % a few items
    r = T.gmf_radar_type == base(j);
    if named(j)
        r = r & contains(fillmissing(T.equip_name, "constant", ""), name_text(j));
        if ~any(r)
            error("retune:replaceTypes", "%s matches no record.", from_types(j));
        end
    end
    if any(k(r) > 0)
        error("retune:replaceTypes", "%s takes records that %s already takes.", from_types(j), from_types(max(k(r))));
    end
    k(r) = j;
end
hit = k > 0;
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
