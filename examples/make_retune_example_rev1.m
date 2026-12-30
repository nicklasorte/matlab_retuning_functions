function [gmf_xlsx, inputs_xlsx] = make_retune_example_rev1(folder, fixture_dir)
%make_retune_example_rev1  Two small made-up Excel files that run the whole pipeline in a few minutes, without terrain.
%
%   [gmf_xlsx, inputs_xlsx] = make_retune_example_rev1(folder, fixture_dir)
%   writes gmf_example.xlsx and inputs_example.xlsx in folder. fixture_dir
%   is the made-up link budget configuration in matlab_retuning_linkbudget
%   (tests/fixtures/config).
%
%   Five records of three radars at made-up places less than 1 km apart:
%   an ASR-9 (2705 and 2715 MHz), an ASR-11 (2750 and 2760 MHz), and a
%   WSR-88D (2765 MHz). Under 1 km, the pipeline uses free-space loss. The
%   weather radar moves to 2900 to 3000 MHz, and the others to 2800 to
%   2900 MHz. Every value is invented; no GMF data. The exact search assigns
%   the frequencies, so no Python is needed.
%
%   Built-ins: writetable, cell2table, writelines, copyfile. The inputs
%   workbook comes from pack_csvs_to_workbook_rev1.

arguments
    folder (1, 1) string
    fixture_dir (1, 1) string {mustBeFolder}
end

cfg = fullfile(folder, "sheets");
if ~isfolder(cfg)
    mkdir(cfg);
end
faa = "Federal Aviation Administration";
doc = "Commerce, Department of";
aero = "Aeronautical Radionavigation";
met = "Meteorological Aids";
rows = {
    "FAA 000101", 2705, aero, "TESTVILLE A", "VA", "20", "G,ASR-9",   38.000, -77.000, faa, ""
    "FAA 000102", 2715, aero, "TESTVILLE A", "VA", "20", "G,ASR-9",   38.000, -77.000, faa, ""
    "FAA 000103", 2750, aero, "TESTVILLE B", "VA", "15", "G,ASR-11",  38.005, -77.000, faa, ""
    "FAA 000104", 2760, aero, "TESTVILLE B", "VA", "15", "G,ASR-11",  38.005, -77.000, faa, ""
    "C   000105", 2765, met,  "WXTOWN",      "VA", "30", "G,WSR-88D", 38.000, -77.006, doc, ""
    };
gmf = cell2table(rows, VariableNames=["SER", "FRQMHz", "Service", "XAL", "XSC", "XAH", "XEQ", ...
    "XLatDD", "XLonDD", "Agency", "SUP"]);
gmf.GmfRow = (1:height(gmf))';
gmf_xlsx = fullfile(folder, "gmf_example.xlsx");
writetable(gmf, gmf_xlsx, WriteMode="replacefile");

lb = ["radar_systems"; "tx_emission_masks"; "rx_selectivity"; "pair_inputs"; "run_settings"; "gmf_equipment_map"];
for f = lb'
    copyfile(fullfile(fixture_dir, f + "_rev1.csv"), fullfile(cfg, f + "_rev1.csv"));
end
writelines(["pathloss_freq_mhz,2700,MHz,made-up,"; "profile_spacing_m,100,m,made-up,"; "itm_p2p_mdvar,13,,made-up,"; ...
    "se_fdr_db,0,dB,made-up,"; "mag_method,made-up method text,,made-up,"], fullfile(cfg, "run_settings_rev1.csv"), WriteMode="append");
ps = ["setting", "value"
    "separation_ceiling_mhz", "40"; "optional_in_db", "NaN"; "optional_separation_mhz", "1"
    "sync_off_axis_lo_deg", "100"; "sync_off_axis_hi_deg", "170"; "step1_phase", "p1"; "step2_phase", "p2"
    "unblock_phase", "p2"; "max_blocker_rounds", "1"; "blocker_radar_types", "WSR-88D"
    "blocker_band_phases", "NEXRAD=p1"; "whatif_bands_mhz", "2800-2900"; "dropped_margin_db", "20"
    "gain_el_step_deg", "0.5"; "gain_el_round_deg", "0.5"; "gain_el_pad_deg", "0.2"
    "nexrad_pattern", "roc_spec"; "gain_models", "ASR-9=asr9;ASR-11=asr11;WSR-88D=nexrad"
    "sync_radar_types", "ASR-9;ASR-11"; "sync_variant", "sync"; "sync_check_type", "ASR-11"
    "sync_check_dbi", "NaN"; "lb_in_kind", "made-up kind"; "lb_notes", "made-up note"
    "stop_after_step", "3"; "step3_engine", "exact"];
ga = ["setting", "value"
    "p1_move_family", "NEXRAD"; "p1_from_lo_mhz", "2700"; "p1_from_hi_mhz", "2800"
    "p1_to_lo_mhz", "2900"; "p1_to_hi_mhz", "3000"; "p1_search_order", "high_first"
    "p1_optional_from_hi_mhz", "2800"; "p1_avoid_below_mhz", "2900"
    "p2_move_family", "ATC"; "p2_from_lo_mhz", "2700"; "p2_from_hi_mhz", "2800"
    "p2_to_lo_mhz", "2800"; "p2_to_hi_mhz", "2900"; "p2_search_order", "high_first"
    "p2_optional_from_hi_mhz", "2800"; "p2_avoid_below_mhz", "2800"; "p2_after", "p1"
    "raster_mhz", "1"; "move_whole_radar", "true"; "pop_size", "8"; "max_pop_size", "32"
    "max_iter", "100"; "max_num_no_change", "10"; "max_generations_factor", "3"];
writelines(ga(:, 1) + "," + ga(:, 2), fullfile(cfg, "ga_settings_rev1.csv"));
writelines(ps(:, 1) + "," + ps(:, 2), fullfile(cfg, "pipeline_settings_rev1.csv"));
writelines("gmf_serial,reason,source", fullfile(cfg, "gmf_exclusions_rev1.csv"));
writelines("location_key,simultaneous,reason,source", fullfile(cfg, "gmf_shared_locations_rev1.csv"));
sheets = [lb; "ga_settings"; "pipeline_settings"; "gmf_exclusions"; "gmf_shared_locations"];
inputs_xlsx = fullfile(folder, "inputs_example.xlsx");
pack_csvs_to_workbook_rev1([], fullfile(cfg, sheets + "_rev1.csv"), sheets, inputs_xlsx);
end
