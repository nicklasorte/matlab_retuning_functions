function C = retune_test_chain_rev1(L, folder, upto)
%retune_test_chain_rev1  Test helper: run the step 1 and step 2 stages on the made-up laydown.
%
%   C = retune_test_chain_rev1(L, folder, upto) takes the laydown of
%   retune_test_laydown_rev1 and runs, in folder, the stages up to upto:
%     "clean"        radar CSV (run_inventory_rev1; no site map)
%     "pathloss"     retune_step2_pathloss_rev1 (free space only)
%     "gain"         retune_step2_gain_rev1
%     "sync"         retune_step2_sync_gain_rev1 (variant "sync")
%     "link_budget"  retune_step2_link_budget_rev1 (ceiling 40 MHz)
%   Run id "t". C: clean, d2, pathloss, mag, mag_sync, lb (file paths of
%   what ran), mag_cache.

arguments
    L (1, 1) struct
    folder (1, 1) string
    upto (1, 1) string {mustBeMember(upto, ["clean", "pathloss", "gain", "sync", "link_budget"])}
end

order = ["clean", "pathloss", "gain", "sync", "link_budget"];
n = find(order == upto);
d1 = fullfile(folder, "step1");
C.d2 = fullfile(folder, "step2");
C.mag_cache = fullfile(folder, "cache", "mag");
[~, ~, out] = run_inventory_rev1([], L.gmf_xlsx, L.equip_map, d1, run_id="t", exclusion_csv=L.exclusion_csv, ...
    shared_locations_csv=L.shared_csv, allowed_root=folder);
C.clean = out(1);
if n >= 2
    C.pathloss = retune_step2_pathloss_rev1([], L.env, radar_csv=C.clean, config_dir=L.config_dir, states=strings(1, 0), ...
        dropped_margin_db=20, cache_dir=fullfile(folder, "cache", "pieces"), out_folder=C.d2, run_id="t");
end
if n >= 3
    g = L.grid;
    C.mag = retune_step2_gain_rev1([], L.env, pathloss_csv=C.pathloss, config_dir=L.config_dir, types=L.gain_types, ...
        models=L.gain_models, nexrad_pattern=g.nexrad_pattern, el_step_deg=g.el_step_deg, el_round_deg=g.el_round_deg, ...
        el_pad_deg=g.el_pad_deg, cache_dir=C.mag_cache, out_folder=C.d2);
end
if n >= 4
    C.mag_sync = retune_step2_sync_gain_rev1([], L.env, run_id="t", out_folder=C.d2, cache_dir=C.mag_cache, ...
        sync_types=L.sync_types, off_axis_deg=[100 170], nexrad_pattern=g.nexrad_pattern, el_step_deg=g.el_step_deg, ...
        el_pad_deg=g.el_pad_deg, el_round_deg=g.el_round_deg, variant="sync", check_type="ASR-11", check_dbi=NaN);
end
if n >= 5
    C.lb = retune_step2_link_budget_rev1([], L.env, radar_csv=C.clean, config_dir=L.config_dir, out_folder=C.d2, ...
        run_id="t", states=strings(1, 0), mag_variant="sync", in_db_override=NaN, separation_ceiling_mhz=40, ...
        in_kind="made-up kind", notes="made-up note");
end
end
