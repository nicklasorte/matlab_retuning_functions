function k = cpsat_optional_settings_rev1(app)
%cpsat_optional_settings_rev1  CP-SAT settings a scenario may set that the baseline sheet may lack.
%
%   k = cpsat_optional_settings_rev1(app) returns their names
%   (read_cpsat_settings_rev1 describes each one).
arguments
    app %#ok<INUSA> headless-first signature
end
k = ["gmf_cap"; "baseline"; "margin_mhz"; "margin_case"; "margin_w"; "margin_rank"; "no_working_separation_mhz"
    "nc_clear_ref_mhz"; "nc_nexrad_band_mhz"; "nc_nexrad_soft_top_mhz"; "nc_guard_thresholds_mhz"; "nc_floor_mhz"
    "nc_keep_at_or_below_mhz"; "nc_stage_b_mode"; "separation"; "calculated_ceiling_mhz"; "gmf_cap_from_mhz"; "hybrid"; "two_freq_agencies"
    "channel_limits"; "limits_floor_mhz"; "nexrad_fixed"; "first_goal"; "waves_last"
    "atc_emission_band_mhz"; "atc_edge_att_db"; "todays_separation_pairs"];
end
