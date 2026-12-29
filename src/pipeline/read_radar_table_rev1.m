function radars = read_radar_table_rev1(app, radar_csv)
%read_radar_table_rev1  Step 1's clean radar table, with not_simultaneous_group as text.
%
%   radars = read_radar_table_rev1(app, radar_csv) reads the table as
%   readtable does and keeps not_simultaneous_group ("" for none) as text.
%   Few records have a group, so readtable's type detection sees a blank
%   column, reads it as numbers, and turns every group into NaN: the pairs
%   that never operate at the same time would stay in the link budget.
%
%   Built-ins: detectImportOptions, setvartype, readtable, fillmissing.
arguments
    app %#ok<INUSA> headless-first signature
    radar_csv (1, 1) string {mustBeFile}
end
o = detectImportOptions(radar_csv, TextType="string", Delimiter=",");
o = setvartype(o, "not_simultaneous_group", "string");
radars = readtable(radar_csv, o);
radars.not_simultaneous_group = strtrim(fillmissing(radars.not_simultaneous_group, "constant", ""));
end
