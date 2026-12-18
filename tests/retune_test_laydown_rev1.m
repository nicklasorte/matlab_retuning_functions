function L = retune_test_laydown_rev1(testCase, folder)
%retune_test_laydown_rev1  Test helper: a tiny made-up laydown and its inputs.
%
%   L = retune_test_laydown_rev1(testCase, folder) puts the pipeline code
%   and the sibling dependency repos on the path (PathFixture, so the path
%   is restored after the test) and writes, in folder, a made-up GMF Excel
%   file and a link budget configuration. Every value is invented; no GMF
%   data.
%
%   Laydown: five records at three sites, every pair under 1 km, so step 2
%   uses free-space path loss and reads no terrain:
%     site A (38.000 N, 77.000 W), ASR-9, 20 m: 2705 and 2715 MHz
%     site B (38.005 N, 77.000 W), ASR-11, 15 m: 2750 and 2760 MHz
%     site C (38.000 N, 77.006 W), WSR-88D, 30 m: 2765 MHz
%   A to B is 0.556 km, A to C 0.526 km, B to C 0.763 km.
%
%   L: root (dependency repo folder), gmf_xlsx, config_dir (the link
%   budget fixture configuration of matlab_retuning_linkbudget plus the
%   path loss settings the step 2 code reads), equip_map, exclusion_csv,
%   shared_csv (empty lists), deps (name, ref, commit of each sibling),
%   env (the env struct the step 2 functions take; outputs allowed under
%   folder; ext_root is folder too, so no stage is pointed at the sibling
%   clones, which are only read through the path), grid (gain-table grid settings), gain_types, gain_models,
%   sync_types.

arguments
    testCase matlab.unittest.TestCase
    folder (1, 1) string
end

here = fileparts(mfilename("fullpath"));
root = string(fullfile(here, "..", ".."));
lb = fullfile(root, "matlab_retuning_linkbudget");
if ~isfolder(lb)
    root = string(fullfile(here, "..", "external"));
    lb = fullfile(root, "matlab_retuning_linkbudget");
end
testCase.fatalAssertTrue(isfolder(lb), "matlab_retuning_linkbudget not in external/ or beside this repo");
s = dir(root);
root = string(s(1).folder);
paths = [fullfile(here, "..", "src", "pipeline"), fullfile(here, "..", "src", "optimize"), ...
    fullfile(root, "matlab_retuning_linkbudget", "src"), fullfile(root, "matlab_gmf_functions", "src"), ...
    fullfile(root, "matlab_gmf_functions", "tests"), fullfile(root, "FDR_itu_337", "src"), ...
    fullfile(root, "mutual_antenna_gain"), fullfile(root, "matlab_itm")];
for p = paths
    testCase.fatalAssertTrue(isfolder(p), "missing dependency folder " + p);
    testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p));
end
names = ["matlab_gmf_functions"; "matlab_retuning_linkbudget"; "matlab_itm"; "FDR_itu_337"; "mutual_antenna_gain"];
refs = strings(numel(names), 1);
for k = 1:numel(names)
    refs(k) = retune_head_commit_rev1(fullfile(root, names(k)));
end
L.root = root;
L.deps = table(names, extractBefore(refs, 8), extractBefore(refs, 8), VariableNames=["name", "ref", "commit"]);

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
for v = ["SER", "Service", "XAL", "XSC", "XAH", "XEQ", "Agency", "SUP"]
    gmf.(v) = string(gmf.(v));
end
gmf.GmfRow = (1:height(gmf))';
if ~isfolder(folder)
    mkdir(folder);
end
L.gmf_xlsx = fullfile(folder, "gmf_made_up.xlsx");
writetable(gmf, L.gmf_xlsx);

L.config_dir = fullfile(folder, "config");
copyfile(fullfile(lb, "tests", "fixtures", "config"), L.config_dir);
% Settings the step 2 path loss and link budget code read, beyond the
% fixture's (made-up values).
writelines(["pathloss_freq_mhz,2700,MHz,made-up,"; "profile_spacing_m,100,m,made-up,"; ...
    "itm_p2p_mdvar,13,,made-up,"; "se_fdr_db,0,dB,made-up,"; ...
    "mag_method,made-up method text,,made-up,"], fullfile(L.config_dir, "run_settings_rev1.csv"), WriteMode="append");
L.equip_map = fullfile(L.config_dir, "gmf_equipment_map_rev1.csv");
L.exclusion_csv = fullfile(folder, "exclusions.csv");
writelines("gmf_serial,reason,source", L.exclusion_csv);
L.shared_csv = fullfile(folder, "shared.csv");
writelines("location_key,simultaneous,reason,source", L.shared_csv);
L.env = struct(ext_root=folder, deps=L.deps, use_pool=false, allowed_root=folder, code_commit="abcdef1");
L.grid = struct(nexrad_pattern="roc_spec", el_step_deg=0.5, el_round_deg=0.5, el_pad_deg=0.2);
L.gain_types = ["ASR-9"; "ASR-11"; "WSR-88D"];
L.gain_models = ["asr9"; "asr11"; "nexrad"];
L.sync_types = ["ASR-9"; "ASR-11"];
end
