function [P, E, info] = cpsat_problem_rev1(app, gmf, lb, ga_settings, c, step1_phase, step2_phase)
%cpsat_problem_rev1  Records and rows for the CP-SAT step 3.
%
%   [P, E, info] = cpsat_problem_rev1(app, gmf, lb, ga_settings, c,
%   step1_phase, step2_phase) builds the record table and the rows of the
%   CP-SAT step 3 from the step 1 table gmf, the link budget lb, the GA
%   settings (the two phases say which records move in which step), and
%   the CP-SAT settings c (read_cpsat_settings_rev1).
%
%   - A record moves in step 1 or 2 as load_ga_phase_inputs_rev1 says for
%     the two phases; records of c.nexrad_family in c.add_nexrad_band_mhz
%     move in step 1 too.
%   - c.move_all_atc: every record of c.atc_family may move (step 2).
%   - c.single_freq_atc: each radar of c.atc_family keeps one record.
%     keep_rule lowest_in_band keeps the lowest record in c.keep_band_mhz,
%     or the lowest record when none is there; keep_existing keeps the
%     highest record at or above the band's top and holds it in place. The
%     other records retire (radars of c.two_freq_agencies keep every
%     record): with c.release_first they leave the problem
%     (they bind nothing); otherwise they stay fixed on their frequency in
%     a group of their own until their radar switches.
%
%   - c.gmf_cap = "radar" (absent: "record", the link budget's own cap): a
%     row's requirement is the smaller of its link budget value and today's
%     smallest separation between any records of the two radars, retired
%     records included (rows within one radar keep their value).
%     c.gmf_cap = "radar_kept": the same, but a record pair that is both
%     retired doesn't count (red team 2026-12-16 RT-01 sensitivity case).
%     With c.gmf_cap_from_mhz, only rows needing at least that many MHz
%     are capped (Nick, December 18, 2026: the 100 MHz pairs only).
%
%   - c.todays_separation_pairs (record ids, two columns): rows between the
%     two radars need at most today's smallest separation between any of
%     their records, retired records included, whatever their size
%     (info.n_listed_rows rows lowered; marked radar_capped too).
%
%   P  table: radar_id, radar_type, family, radar_group, step (1, 2, or 0
%      for records that don't move), mover, current_freq_mhz,
%      radar_serials (every GMF record of the radar, ";" in frequency
%      order), released_serials and released_freq_mhz (the radar's
%      retired records, on each of its records that doesn't retire)
%   E  table: tx, rx, required_mhz (one row per directed pair),
%      required_lb_mhz (the link budget's value before the radar cap),
%      radar_capped (true where the radar cap lowered the row)
%   info  struct: n_nex_added, n_atc_added, n_retired, n_stay, n_radar_capped
%
%   Built-ins: unique, ismember, setdiff (per-radar pick rule; splitapply
%   considered, but the rule needs the band test per group).
arguments (Input)
    app
    gmf table
    lb table
    ga_settings table
    c (1, 1) struct
    step1_phase (1, 1) string
    step2_phase (1, 1) string
end
arguments (Output)
    P {must_be_separation_table_rev1(P, "current_freq_mhz")}
    E {must_be_separation_table_rev1(E, "required_mhz")}
    info (1, 1) struct
end
[R1, edges] = load_ga_phase_inputs_rev1(app, gmf, lb, ga_settings, step1_phase);
R2 = load_ga_phase_inputs_rev1(app, gmf, lb, ga_settings, step2_phase);
[~, k] = ismember(string(R2.radar_id), string(gmf.gmf_serial));
fam = string(gmf.family(k));
atc = fam == c.atc_family;
nex = fam == c.nexrad_family;
step0 = zeros(height(R2), 1);
step0(R2.moving) = 2;
step0(R1.moving) = 1;
cur = R2.current_freq_mhz;
grp = double(R2.radar_group);
add = step0 == 0 & nex & cur >= c.add_nexrad_band_mhz(1) & cur < c.add_nexrad_band_mhz(2);
step0(add) = 1;
info = struct(n_nex_added=nnz(add), n_atc_added=0, n_retired=0, n_stay=0, n_radar_capped=0, n_listed_rows=0);
ids = string(R2.radar_id);
grp0 = grp;    % radars before retired records get groups of their own
retire = false(height(R2), 1);
if c.move_all_atc
    adda = step0 == 0 & atc;
    step0(adda) = 2;
    info.n_atc_added = nnz(adda);
end
keep_rec = true(height(R2), 1);
if c.single_freq_atc
    g = string(grp);
    retire = false(height(R2), 1);
    stay = false(height(R2), 1);
    if c.keep_rule == "keep_existing" || c.release_first
        g_list = unique(g(atc))';            % every ATC radar drops to one record
    else
        g_list = unique(g(atc & step0 > 0))';   % moving ATC radars only
    end
    if isfield(c, "two_freq_agencies") && ~isempty(c.two_freq_agencies)
        % Radars of these agencies keep every record (Nick, December 18,
        % 2026). Built-ins: startsWith on the id prefix.
        two = false(height(R2), 1);
        for a = c.two_freq_agencies(:)'
            two = two | startsWith(ids, a + " ");
        end
        g_list = setdiff(g_list, unique(g(two)), "stable");
    end
    for gg = g_list
        r = find(g == gg);
        if numel(r) < 2, continue, end
        f_r = cur(r);
        inb = f_r >= c.keep_band_mhz(1) & f_r < c.keep_band_mhz(2);
        if c.keep_rule == "keep_existing" && any(f_r >= c.keep_band_mhz(2))
            [~, kk] = max(f_r .* (f_r >= c.keep_band_mhz(2)));
            keep = r(kk);
            stay(keep) = true;
        elseif any(inb)
            rb = r(inb);
            [~, kk] = min(f_r(inb));
            keep = rb(kk);
        else
            [~, kk] = min(f_r);
            keep = r(kk);
        end
        retire(setdiff(r, keep)) = true;
    end
    step0(stay) = 0;
    info.n_stay = nnz(stay);
    % Rows between a retired record and its own radar's records go.
    [~, it] = ismember(string(edges.tx), ids);
    [~, ir] = ismember(string(edges.rx), ids);
    own = (it > 0 & retire(max(it, 1))) | (ir > 0 & retire(max(ir, 1)));
    same = it > 0 & ir > 0;
    same(same) = grp(it(same)) == grp(ir(same));
    edges = edges(~(own & same), :);
    step0(retire) = 0;
    grp(retire) = max(grp) + (1:nnz(retire))';
    info.n_retired = nnz(retire);
    if c.release_first
        keep_rec = ~retire;
        edges = edges(~(ismember(string(edges.tx), ids(retire)) | ismember(string(edges.rx), ids(retire))), :);
    end
end
edges.required_lb_mhz = double(edges.required_mhz);    % the link budget's value (red team RT-02)
edges.radar_capped = false(height(edges), 1);
if isfield(c, "gmf_cap") && ismember(c.gmf_cap, ["radar", "radar_kept"])
    % Today's smallest separation between the two radars, over all their
    % records (retired included); radar_kept skips record pairs that are
    % both retired (red team 2026-12-16 RT-01). Built-ins: abs, min with
    % "all" on implicit expansion; pdist2 considered, but it needs the
    % Statistics toolbox.
    [~, it] = ismember(string(edges.tx), ids);
    [~, ir] = ismember(string(edges.rx), ids);
    req = double(edges.required_mhz);
    from = -Inf;
    if isfield(c, "gmf_cap_from_mhz") && isfinite(c.gmf_cap_from_mhz)
        from = c.gmf_cap_from_mhz;
    end
    for q = find(it > 0 & ir > 0 & req >= from)'
        ga = grp0(it(q)); gb = grp0(ir(q));
        if ga == gb, continue, end
        ia = find(grp0 == ga); ib = find(grp0 == gb);
        d = abs(cur(ia) - cur(ib)');
        if c.gmf_cap == "radar_kept"
            d(retire(ia) & retire(ib)') = Inf;
        end
        d = min(d, [], "all");
        if d < req(q)
            req(q) = d;
            edges.radar_capped(q) = true;
        end
    end
    edges.required_mhz = req;
end
if isfield(c, "todays_separation_pairs") && ~isempty(c.todays_separation_pairs)
    [~, it] = ismember(string(edges.tx), ids);
    [~, ir] = ismember(string(edges.rx), ids);
    listed = false(height(edges), 1);
    for g2 = listed_radar_pairs_rev1(app, c.todays_separation_pairs, ids, grp0, "retune:cpsatProblem")'
        d = min(abs(cur(grp0 == g2(1)) - cur(grp0 == g2(2))'), [], "all");
        if d == 0
            error("retune:cpsatProblem", "A listed pair shares a channel today, so it has no separation to keep (%s).", ...
                strjoin(ids(ismember(grp0, g2)), ", "));
        end
        q = false(height(edges), 1);
        on = it > 0 & ir > 0;
        q(on) = all(sort([grp0(it(on)), grp0(ir(on))], 2) == sort(g2)', 2);
        q = q & double(edges.required_mhz) > d;
        edges.required_mhz(q) = d;
        listed = listed | q;
    end
    edges.radar_capped = edges.radar_capped | listed;
    info.n_listed_rows = nnz(listed);
end
% Every GMF record of the record's radar (grp0, before retiring), in
% frequency order, and the radar's retired records on each record that
% stays (Nick, December 17, 2026: "add both gmf assignment numbers to the
% row for the atc, even though we drop one assignment"). Built-ins:
% unique, sort, strjoin, compose.
% Partners that step 1 merged into a record (merged_serials, when the
% table has it) follow their record.
merged = strings(height(R2), 1);
if ismember("merged_serials", string(gmf.Properties.VariableNames))
    m = string(gmf.merged_serials(k));
    m(ismissing(m)) = "";
    merged = m;
end
with_merged = ids;
with_merged(merged ~= "") = ids(merged ~= "") + ";" + merged(merged ~= "");
radar_serials = strings(height(R2), 1);
released_serials = strings(height(R2), 1);
released_freq = strings(height(R2), 1);
for gg = unique(grp0)'
    r = find(grp0 == gg);
    [~, o] = sort(cur(r));
    r = r(o);
    radar_serials(r) = strjoin(with_merged(r), ";");
    rr = r(retire(r));
    if ~isempty(rr)
        released_serials(r(~retire(r))) = strjoin(ids(rr), ";");
        released_freq(r(~retire(r))) = strjoin(compose("%g", cur(rr)), ";");
    end
end
P = table(ids, string(R2.radar_type), fam, grp, step0, double(step0 > 0), cur, ...
    radar_serials, released_serials, released_freq, ...
    VariableNames=["radar_id", "radar_type", "family", "radar_group", "step", "mover", "current_freq_mhz", ...
    "radar_serials", "released_serials", "released_freq_mhz"]);
P = P(keep_rec, :);
E = table(string(edges.tx), string(edges.rx), double(edges.required_mhz), edges.required_lb_mhz, edges.radar_capped, ...
    VariableNames=["tx", "rx", "required_mhz", "required_lb_mhz", "radar_capped"]);
info.n_radar_capped = nnz(E.radar_capped);     % rows left in the problem
end
