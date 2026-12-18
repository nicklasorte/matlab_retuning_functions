function out_csv = retune_step2_pathloss_rev1(app, env, opts)
%retune_step2_pathloss_rev1  Step 2: pair screen, ITM path loss by receiver, dropped-pair check.
%
%   out_csv = retune_step2_pathloss_rev1(app, env, radar_csv=...,
%   config_dir=..., states=..., dropped_margin_db=..., cache_dir=...,
%   out_folder=..., run_id=...) reads the step 1 radar CSV and the link
%   budget configuration, keeps the radars in the listed states (both ends
%   of every pair; [] for every radar, and the run id gets
%   _partial_<states>), and:
%
%     1. builds the directed record pairs, the smooth-earth screen, and the
%        categories (colocated, cosited, free_space, itm), with a hash of
%        every screen input;
%     2. computes ITM point-to-point path loss for every itm pair inside the
%        screen and for the dropped pairs within dropped_margin_db, one
%        piece per receiver location; each path runs once (cache_dir);
%     3. stops if a dropped pair's terrain loss is below its required path
%        loss (retune:screenMissed).
%
%   Writes step2_pathloss_<run_id>.csv (split: repeated values in
%   companion CSVs; read it with read_split_csv_rev1), a log, and
%   step2_itm_pathloss_<run_id>.csv: the least data another run needs to
%   skip the terrain work, one row per ITM path (tx_serial, rx_serial,
%   pathloss_db, elev_tx_deg, elev_rx_deg; 17 significant digits). Nick,
%   December 15, 2026: just path loss, takeoff angles, and the ids.
%
%   pathloss_lookup: that file from an earlier run ("" to compute). With
%   it, every ITM path comes from the file instead of terrain, and a path
%   the file lacks stops the run (retune:pathlossLookup); the outputs are
%   the same as the run that wrote the file.
%
%   tf_itm_dll: true for SEADLib's ITM DLL with the USGS terrain in
%   seadlib_dir (Windows only; itm_seadlib_compute_rev1), with smooth-earth
%   takeoff angles, in place of matlab_itm. Its cache is kept apart from
%   matlab_itm's (the engine is part of the cache key).
%
%   screen_cases: a table with in_db (NaN for the pair inputs) and
%   itm_reliability_pct, one row per link budget case
%   (retune_step2_cases_rev1). The screen runs once per distinct pair of
%   values and keeps the union (combine_screens_rev1), and ITM gets every
%   reliability as one array, so each terrain profile is read once. The
%   pair table then has a path loss column per reliability,
%   pathloss_db_r<value> (r20 for 20 percent, r0_5 for 0.5), and
%   pathloss_db is the run setting's reliability, which must be one of
%   them. Not with tf_itm_dll (one reliability). With pathloss_lookup, the
%   file must hold a column for every reliability.
%
%   extra_reliabilities: more ITM reliabilities to compute for every path
%   without widening the screen (the merged stage 2a passes every
%   reliability of the cases sheet, so the path cache key doesn't depend on
%   which cases run; Nick, December 17, 2026, 23:07).
%
%   env: ext_root (dependency folders), deps (pinned commits),
%   use_pool (parfor over pieces).
%
%   Built-ins: readtable, parpool, parfevalOnAll; the free-space loss is
%   the standard 32.45 + 20 log10(f MHz) + 20 log10(d km).

arguments
    app
    env (1, 1) struct
    opts.radar_csv (1, 1) string
    opts.config_dir (1, 1) string
    opts.states (1, :) string
    opts.dropped_margin_db (1, 1) double
    opts.cache_dir (1, 1) string
    opts.out_folder (1, 1) string
    opts.run_id (1, 1) string
    opts.pathloss_lookup (1, 1) string = ""
    opts.tf_itm_dll (1, 1) logical = false
    opts.seadlib_dir (1, 1) string = "C:\USGS"
    opts.screen_cases table = table()
    opts.extra_reliabilities (1, :) double = []
end

run_id = opts.run_id;
if ~isempty(opts.states)
    run_id = run_id + "_partial_" + retune_states_tag_rev1(opts.states);
end
if ~isfolder(opts.out_folder)
    mkdir(opts.out_folder);
end
diary(fullfile(opts.out_folder, "step2_pieces_log_" + run_id + ".txt"));
cleanup = onCleanup(@() diary("off"));

radars = readtable(opts.radar_csv, TextType="string", Delimiter=",");
radars.not_simultaneous_group = fillmissing(string(radars.not_simultaneous_group), "constant", "");
if ~isempty(opts.states)
    radars = radars(ismember(radars.state, opts.states), :);
end
cfg = load_link_budget_config_rev1(app, opts.config_dir);
s = cfg.settings;
deps = env.deps;

% Reliabilities: the run setting, every case's when cases are given, and
% extra_reliabilities (the merged stage passes every reliability of the
% cases sheet, so the cache key stays the same whichever cases run).
rels = s.itm_reliability_pct;
cases = opts.screen_cases;
multi = ~isempty(cases) || ~isempty(opts.extra_reliabilities);
if multi
    if opts.tf_itm_dll
        error("retune:linkBudgetCases", "The SEADLib DLL engine takes one reliability; link budget cases need matlab_itm.");
    end
    rels = unique([rels; opts.extra_reliabilities(:)]);
    if ~isempty(cases)
        rels = unique([rels; cases.itm_reliability_pct(:)]);
    end
    rels = rels(:)';
end

% ---- Screen and categories ----------------------------------------------
t0 = tic;
pairs = build_pair_list_rev1(app, radars);
otr = fdr_type_pairs_rev1(app, cfg);
use_pool = env.use_pool;
if use_pool && isempty(gcp("nocreate"))
    parpool("Processes");
end
if use_pool && ~isdeployed                          % a compiled app has the code built in
    parfevalOnAll(@addpath, 0, fullfile(env.ext_root, "matlab_itm"));
    parfevalOnAll(@addpath, 0, fullfile(env.ext_root, "matlab_retuning_linkbudget", "src"));
end
if isempty(cases)
    screen = smooth_earth_screen_rev1(app, pairs, radars, cfg, otr, parallel=use_pool);
else
    % One screen per distinct (I/N, reliability); the union covers every case.
    cfgs = case_screen_configs_rev1(app, cfg, cases);
    screens = cell(1, numel(cfgs));
    for k = 1:numel(cfgs)
        screens{k} = smooth_earth_screen_rev1(app, pairs, radars, cfgs{k}, otr, parallel=use_pool);
        fprintf("Screen %d of %d (reliability %g%%): %d pairs inside\n", k, numel(cfgs), ...
            cfgs{k}.settings.itm_reliability_pct, nnz(screens{k}.within_se));
    end
    screen = combine_screens_rev1(app, screens);
    fprintf("Union of %d screens: %d pairs inside\n", numel(cfgs), nnz(screen.within_se));
end
screen = classify_pairs_rev1(app, screen, radars, cfg);
screen_hash = screen_hash_rev1(radars, cfg, deps);    % same recipe the link budget stage checks
fprintf("Screen hash: %s\n", screen_hash);

% ---- Path loss pieces -----------------------------------------------------
climates = ["equatorial", "continental subtropical", "maritime subtropical", "desert", ...
    "continental temperate", "maritime temperate over land", "maritime temperate over sea"];
sig = struct( ...
    f_mhz=s.pathloss_freq_mhz, reliability=rels, confidence=s.itm_confidence_pct, ...
    spacing_m=s.profile_spacing_m, climate=find(climates == lower(string(s.itm_radio_climate))), ...
    epsilon=s.ground_permittivity, sigma=s.ground_conductivity_s_per_m, mdvar=s.itm_p2p_mdvar, ...
    polarization=lower(string(s.polarization)), terrain_source="auto", download=true, ...
    itm_commit=deps.ref(deps.name == "matlab_itm"));
[pieces, map] = build_rx_pieces_rev1(app, screen, radars, dropped_margin_db=opts.dropped_margin_db);
compute_fn = [];
if opts.tf_itm_dll
    % SEADLib DLL engine: the cache key names it, so its paths never mix
    % with matlab_itm's; the folder only says where the DLL is.
    sig.engine = "seadlib_dll";
    sig.terrain_source = "seadlib_usgs";
    sig.takeoff_angles = "smooth_earth";
    dll_sig = sig;
    dll_sig.seadlib_dir = opts.seadlib_dir;
    compute_fn = @(t, r, progress) itm_seadlib_compute_rev1(t, r, dll_sig, progress=progress);   % wait bar per path
    fprintf("Path loss engine: SEADLib ITM DLL, USGS terrain in %s, smooth-earth takeoff angles\n", opts.seadlib_dir);
end
if opts.pathloss_lookup == ""
    info = run_rx_pieces_rev1(app, pieces, sig, opts.cache_dir, parallel=use_pool, compute_fn=compute_fn);
    pl = collect_rx_pieces_pathloss_rev1(app, pieces, map, sig, opts.cache_dir);
else
    pl = pathloss_lookup_rev1(app, opts.pathloss_lookup, screen, map, rels=rels);
    info = struct(n_computed=0, n_cached=height(pl));
end

% ---- Pair table -----------------------------------------------------------
screen.pathloss_db = NaN(height(screen), 1);
screen.elev_tx_deg = NaN(height(screen), 1);
screen.elev_rx_deg = NaN(height(screen), 1);
screen.dropped_check = false(height(screen), 1);
k_base = find(rels == s.itm_reliability_pct, 1);
screen.pathloss_db(pl.screen_row) = pl.pathloss_db(:, k_base);
rel_cols = strings(1, 0);
if multi
    rel_cols = rel_column_names_rev1(rels);
    for k = 1:numel(rels)
        screen.(rel_cols(k)) = NaN(height(screen), 1);
        screen.(rel_cols(k))(pl.screen_row) = pl.pathloss_db(:, k);
    end
end
screen.elev_tx_deg(pl.screen_row) = pl.elev_tx_deg;
screen.elev_rx_deg(pl.screen_row) = pl.elev_rx_deg;
screen.dropped_check(map.screen_row) = map.dropped_check;
fs = screen.category == "free_space";
screen.pathloss_db(fs) = 32.45 + 20*log10(s.pathloss_freq_mhz) + 20*log10(screen.distance_km(fs));
for k = 1:numel(rel_cols)
    screen.(rel_cols(k))(fs) = screen.pathloss_db(fs);    % free space doesn't depend on reliability
end
% Geometric takeoff angles for free-space paths (heights and distance only;
% built-ins considered: elevation needs ellipsoidal heights, which the step 1
% CSV doesn't carry).
dh = radars.ant_height_m(screen.rx(fs)) - radars.ant_height_m(screen.tx(fs));
screen.elev_tx_deg(fs) = atand(dh ./ (1000*screen.distance_km(fs)));
screen.elev_rx_deg(fs) = -screen.elev_tx_deg(fs);
screen.screen_hash = repmat(screen_hash, height(screen), 1);

% ---- Dropped-pair check ---------------------------------------------------
% Checked dropped pairs whose terrain loss is below the required path loss
% join the link budget with their terrain path loss (Nick, December 15,
% 2026: keep these pairs rather than stop the run).
[screen, n_promoted] = promote_screen_misses_rev1(app, screen);
inside = screen.category == "itm" & logical(screen.within_se);
if any(isnan(screen.pathloss_db(inside)))
    error("retune:step2Coverage", "%d ITM pairs inside the screen have no path loss.", sum(isnan(screen.pathloss_db(inside))));
end
for k = 1:numel(rel_cols)
    if any(isnan(screen.(rel_cols(k))(inside)))
        error("retune:step2Coverage", "%d ITM pairs inside the screen have no %s.", sum(isnan(screen.(rel_cols(k))(inside))), rel_cols(k));
    end
end
checked = screen(screen.dropped_check, :);
min_margin = check_dropped_pairs_rev1(app, checked);

% Columns nothing reads back are not saved; repeated values go to companion CSVs.
saved = removevars(screen, intersect(["same_site", "n0_nunits", "se_model", "se_loss_db"], string(screen.Properties.VariableNames)));
out_csv = fullfile(opts.out_folder, "step2_pathloss_" + run_id + ".csv");
itm_rows = map.screen_row;
L = table(screen.tx_serial(itm_rows), screen.rx_serial(itm_rows), compose("%.17g", screen.pathloss_db(itm_rows)), ...
    compose("%.17g", screen.elev_tx_deg(itm_rows)), compose("%.17g", screen.elev_rx_deg(itm_rows)), ...
    VariableNames=["tx_serial", "rx_serial", "pathloss_db", "elev_tx_deg", "elev_rx_deg"]);
for k = 1:numel(rel_cols)
    L.(rel_cols(k)) = compose("%.17g", screen.(rel_cols(k))(itm_rows));
end
writetable(L, fullfile(opts.out_folder, "step2_itm_pathloss_" + run_id + ".csv"));
write_split_csv_rev1(app, saved, out_csv, groups=step2_split_groups_rev1(app, "pathloss", string(saved.Properties.VariableNames)));
fprintf("Step 2 path loss: %d radars, %d directed pairs (%d colocated, %d free space, %d ITM inside the screen, %d dropped pairs checked)\n", ...
    height(radars), height(screen), sum(screen.category == "colocated"), sum(fs), sum(inside), height(checked));
if opts.pathloss_lookup == ""
    fprintf("Pieces: %d receivers; %d paths computed, %d from cache; %.0f s\n", ...
        height(pieces), sum(info.n_computed), sum(info.n_cached), toc(t0));
else
    fprintf("Pieces: %d receivers; %d pairs from %s, no terrain run; %.0f s\n", ...
        height(pieces), height(pl), opts.pathloss_lookup, toc(t0));
end
fprintf("Dropped-pair check passed: %d pairs joined the link budget; smallest margin of the rest %.1f dB\n", n_promoted, min_margin);
end
