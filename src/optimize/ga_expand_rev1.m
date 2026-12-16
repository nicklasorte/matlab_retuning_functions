function S = ga_expand_rev1(app, P, opts)
%ga_expand_rev1  Expanding-node GA (Nick's MATLAB GA, rev4 node expansion) on a frequency-plan problem.
%
%   S = ga_expand_rev1(app, P) searches for a plan that clears every GA
%   edge of P (build_ga_problem_rev1 or build_staged_problem_rev1) the way
%   Nick's GA does (full_ga_p2p_pop_chunks_expand_node_freq_topfreqrand_rev11
%   with the node expansion of full_ga_p2p_node_fitness_rev4), on arrays:
%
%     1. Order nodes by weight, highest first (ga_order_rev1, option
%        weight): "links" (neighbors plus the node, as
%        weight_idx_cut_deltaF_rev3 builds simple_sort_cell_expanding_weights_idx)
%        or "sum_delta_f" (the sum of the node's required separations, as
%        link_weight_rev3). Each pair is checked in the group of its
%        earlier node.
%     2. Seed each plan from the top half of every node's candidates, high
%        to low (ga_seed_rev1).
%     3. Node expansion: at step k only some rows are active. Option
%        expand: "touching" (default; full_ga_p2p_node_fitness_rev4) keeps
%        the rows whose earlier node is among the first node_steps(k)
%        nodes, so the heaviest nodes are solved first against all their
%        neighbors; "induced" (weight_idx_cut_deltaF_node_add_rev5) keeps
%        only the rows between two of the first node_steps(k) nodes. When
%        the best plan has no active conflict, the next step starts with
%        the same population.
%     4. Each generation, for each plan with a conflict: find the first
%        group in node order with an active conflict. One conflicting row:
%        set 1 is the row's column-1 node (v), set 2 the other end.
%        Several: set 1 is the group's node, set 2 the other ends. First
%        child: set 1 moves to its highest candidate that clears all its
%        active rows (the top candidate if none does). Second child: each
%        set 2 node in turn moves to its highest candidate that clears its
%        rows up to that group's last row (the top if none does). Keep the
%        parent and both children.
%     5. Fitness is the lead: nodes before the first group with a
%        conflict, from a walk down the node order that stops at the
%        first conflict (ga_first_conflict_rev1), so rows further down,
%        whose radars may still change, aren't checked. Select
%        (ga_select_rev1): drop duplicate plans, sort by lead (stable),
%        keep pop_size.
%     6. Stop a population size after max_iter generations, or when the
%        best lead hasn't risen for more than max_num_no_change
%        generations; then double the population (new plans from the same
%        stream) up to max_pop_size; at the largest size, stop.
%
%   Not ported: the fallback band (the pipeline's fallback list equals the
%   main list), per-generation files, and plots.
%
%   S fields: status ("solved" or "not_solved"), plan_mhz and plan_index
%   (per GA column, as ga_solve_rev1), n_conflicts (conflicting GA edges in
%   the plan), weight, expand, node_steps, n_nodes, steps_done (steps whose rows
%   were all cleared), generations, pop_size (at the end), seed, seconds,
%   kept_cols (GA columns kept on their current frequency; plan_index 0),
%   bottlenecks (one row per keep: keep_round, step, prefix_nodes,
%   kept_radar_ids, max_req_mhz of the conflicting rows, n_conflict_rows,
%   lead), first_conflict_count (per node of P: generations x plans in
%   which it was the first conflict).
%
%   Name-value options: weight ("links"; or "sum_delta_f",
%   "pair_delta_f", see ga_order_rev1), expand ("touching"), node_steps (default: 1, 2, 3, 4,
%   6, 8, 12, 16, 24, ... below the node count, then the node count; give
%   the node count alone for rev11's one step), node_weight (for weight
%   "custom"), keep_stuck (false; true: when stuck at max_pop_size, keep a
%   mover of the best plan's first conflict on its current frequency, its
%   whole radar group, log the bottleneck, and go on), max_keeps (Inf),
%   keep_rank (per GA column; when set, the mover of the first conflict
%   with the lowest rank stays, so radars that should move, for example
%   radars in the band being cleared, are kept last),
%   pop_size (16),
%   max_pop_size (64), max_iter (500), max_num_no_change (50), seed (1).
%   Randomness only in seeding, from RandStream("mrg32k3a", Seed=seed).
%
%   Built-ins: RandStream, sparse, max, abs, unique and sortrows (through
%   ga_select_rev1). The Global Optimization Toolbox's ga isn't available.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    opts.weight (1, 1) string = "links"
    opts.expand (1, 1) string = "touching"
    opts.node_steps (1, :) double = []
    opts.pop_size (1, 1) double {mustBeInteger, mustBePositive} = 16
    opts.max_pop_size (1, 1) double {mustBeInteger, mustBePositive} = 64
    opts.max_iter (1, 1) double {mustBeInteger, mustBePositive} = 500
    opts.max_num_no_change (1, 1) double {mustBeInteger, mustBePositive} = 50
    opts.seed (1, 1) double {mustBeInteger, mustBeNonnegative} = 1
    opts.node_weight (:, 1) double = zeros(0, 1)
    opts.keep_stuck (1, 1) logical = false
    opts.max_keeps (1, 1) double = Inf
    opts.keep_rank (:, 1) double = zeros(0, 1)
end

t0 = tic;
if ~isempty(opts.keep_rank) && numel(opts.keep_rank) ~= numel(P.moving_nodes)
    error("retune:gaExpand", "keep_rank needs one value per GA column (%d).", numel(P.moving_nodes));
end
if ~ismember(opts.expand, ["touching", "induced"])
    error("retune:gaExpand", "expand must be ""touching"" or ""induced""; got %s.", opts.expand);
end
n_col = numel(P.moving_nodes);
O = ga_order_rev1([], P, weight=opts.weight, node_weight=opts.node_weight);
n = O.n;
steps = node_step_list(n, opts.node_steps);

% Rows in check order, as positions in node order.
fa = O.pos(O.first);
sb = O.pos(O.second);
vv = O.pos(O.v);
req = O.req(:);
ne = numel(req);
% Candidates by position, high to low (NaN past the end of a list).
nc = cellfun(@numel, O.cand);
CM = NaN(n, max(nc));
for k = 1:n    % pad each list; built-ins considered: lists differ in length
    CM(k, 1:nc(k)) = O.cand{k}(:)';
end
rows_of = accumarray([fa; sb], [(1:ne)'; (1:ne)'], [n 1], @(x) {sort(x)});

% Current frequency and radar group of each GA column (keep_stuck).
n_rad = numel(P.radar_ids);
cur = P.fixed_freq_mhz(n_rad + (1:n_col)');       % ghosts follow the radars, in GA column order
if isfield(P, "radar_group")
    grp = P.radar_group(P.moving_nodes);
else
    grp = (1:n_col)';
end
kept = false(n_col, 1);
fc_count = zeros(P.n_nodes, 1);
bott = table(zeros(0, 1), zeros(0, 1), zeros(0, 1), strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), ...
    VariableNames=["keep_round", "step", "prefix_nodes", "kept_radar_ids", "max_req_mhz", "n_conflict_rows", "lead"]);

rs = RandStream("mrg32k3a", Seed=opts.seed);
pop_size = opts.pop_size;
pop = ga_seed_rev1([], O, pop_size, rs);
k_step = 1;
gens = 0;
gen_here = 0;
best_lead = -Inf;
no_change = 0;
solved = false;
while true
    if opts.expand == "touching"
        act = fa <= steps(k_step);
    else
        act = sb <= steps(k_step);     % sb is the later node, so both ends are in the first nodes
    end
    [lead_now, first_row, clear_now] = score(pop, act);
    if any(~clear_now)
        fc_count = fc_count + accumarray(O.order(fa(first_row(~clear_now))), 1, [P.n_nodes 1]);
    end
    if clear_now(1)
        if k_step == numel(steps)
            solved = true;
            break
        end
        k_step = k_step + 1;    % next step, same population
        best_lead = -Inf;
        no_change = 0;
        continue
    end
    if gen_here >= opts.max_iter || no_change > opts.max_num_no_change
        if pop_size >= opts.max_pop_size
            if ~opts.keep_stuck || height(bott) >= opts.max_keeps
                break
            end
            % Stuck at the largest population: the bottleneck is the best
            % plan's first conflict. A mover in it stays on its current
            % frequency (its whole radar), and the search goes on.
            g = fa(first_row(1));
            in_g = find(fa == g & act);
            Fd = CM(sub2ind(size(CM), 1:n, pop(1, :)));
            rows_g = in_g(abs(Fd(fa(in_g)) - Fd(sb(in_g))) < req(in_g)');
            cand_pos = unique([vv(rows_g); fa(rows_g); sb(rows_g)], "stable");
            col_of_pos = zeros(n, 1);
            [is_m, cm] = ismember(O.order, P.moving_nodes);
            col_of_pos(is_m) = cm(is_m);
            pick = cand_pos(col_of_pos(cand_pos) > 0 & nc(cand_pos) > 1);
            if isempty(pick)
                break
            end
            if ~isempty(opts.keep_rank)
                [~, o] = sort(opts.keep_rank(col_of_pos(pick)));    % stable: ties keep conflict order
                pick = pick(o);
            end
            cols = find(grp == grp(col_of_pos(pick(1))) & ~kept);
            kept(cols) = true;
            for c = cols'    % a radar's records; built-ins considered: one record or two
                q = O.pos(P.moving_nodes(c));
                if q > 0
                    CM(q, :) = NaN;
                    CM(q, 1) = cur(c);
                    nc(q) = 1;
                    pop(:, q) = 1;
                end
            end
            bott(end + 1, :) = {height(bott) + 1, k_step, steps(k_step), strjoin(string(P.radar_ids(P.moving_nodes(cols))), ", "), ...
                max(req(rows_g)), numel(rows_g), lead_now(1)}; %#ok<AGROW> one row per keep
            gen_here = 0;
            best_lead = -Inf;
            no_change = 0;
            continue
        end
        pop_size = min(2 * pop_size, opts.max_pop_size);
        pop = [pop; ga_seed_rev1([], O, pop_size - size(pop, 1), rs)]; %#ok<AGROW> a few doublings
        gen_here = 0;
        best_lead = -Inf;
        no_change = 0;
        continue
    end
    % One generation.
    gens = gens + 1;
    gen_here = gen_here + 1;
    kids = zeros(0, n);
    for d = find(~clear_now)'    % plans with a conflict; built-ins considered: each child depends on its own conflict set
        [c1, c2] = children(pop(d, :), act, fa(first_row(d)));
        kids = [kids; c1; c2]; %#ok<AGROW> two per plan
    end
    allp = [pop; kids];
    l2 = score(allp, act);
    keep = ga_select_rev1([], allp, l2, l2);    % fitness is the lead, as in Nick's GA
    pop = allp(keep(1:min(pop_size, numel(keep))), :);
    if l2(keep(1)) > best_lead
        best_lead = l2(keep(1));
        no_change = 1;
    else
        no_change = no_change + 1;
    end
end

% Plan per GA column.
F = CM(sub2ind(size(CM), (1:n), pop(1, :)));
plan_mhz = NaN(n_col, 1);
plan_index = zeros(1, n_col);
for c = 1:n_col    % movers in or out of the GA order; built-ins considered: ismember per column
    node = P.moving_nodes(c);
    if O.pos(node) > 0
        plan_mhz(c) = F(O.pos(node));
    else
        plan_mhz(c) = P.candidates_mhz{c}(1);     % no edge above 0 MHz: first in its list
    end
    if kept(c)
        plan_index(c) = 0;                          % kept on its current frequency, not a candidate
    else
        plan_index(c) = find(P.candidates_mhz{c} == plan_mhz(c), 1);
    end
end
freq = P.fixed_freq_mhz;
freq(P.moving_nodes) = plan_mhz;
Eg = P.edges(P.edges.required_mhz > 0, :);
n_conf = nnz(abs(freq(Eg.node_a) - freq(Eg.node_b)) < Eg.required_mhz);
status = "not_solved";
if solved && n_conf == 0
    status = "solved";
end
S = struct(status=status, plan_mhz=plan_mhz, plan_index=plan_index, n_conflicts=n_conf, weight=opts.weight, expand=opts.expand, ...
    node_steps=steps, n_nodes=n, steps_done=k_step - double(~solved), generations=gens, pop_size=pop_size, ...
    seed=opts.seed, seconds=toc(t0), kept_cols=find(kept), bottlenecks=bott, first_conflict_count=fc_count);

% ---------------------------------------------------------------------
    function [lead, row, clear_now] = score(pp, act)
        % lead: nodes before the first group with an active conflict (n
        % when none), from a walk that stops at the first conflict
        % (ga_first_conflict_rev1); row: that conflict's row (0 if none).
        Fp = CM(sub2ind(size(CM), repmat(1:n, size(pp, 1), 1), pp));
        [lead, row] = ga_first_conflict_rev1([], Fp, fa, sb, req, act);
        clear_now = row == 0;
    end

    function [c1, c2] = children(dna, act, g)
        % g: position of the first group with a conflict.
        Fd = CM(sub2ind(size(CM), 1:n, dna));
        in_g = find(fa == g & act);
        rows_g = in_g(abs(Fd(fa(in_g)) - Fd(sb(in_g))) < req(in_g)');
        if isscalar(rows_g)
            s1 = vv(rows_g);
            ends = [fa(rows_g), sb(rows_g)];
            s2 = ends(ends ~= s1);
        else
            s1 = g;
            s2 = unique(sb(rows_g), "stable")';
        end
        last_row = find(fa == g, 1, "last");
        c1 = dna;
        c1(s1) = best_index(c1, s1, act, ne);
        c2 = dna;
        for s = s2(:)'
            c2(s) = best_index(c2, s, act, last_row);
        end
    end

    function idx = best_index(dna, s, act, up_to)
        % Highest candidate of node s that clears its active rows up to
        % row up_to against the plan's other ends; 1 (the top) if none.
        r = rows_of{s};
        r = r(act(r) & r <= up_to);
        if isempty(r) || nc(s) == 1
            idx = 1;
            return
        end
        other = fa(r);
        other(other == s) = sb(r(other == s));
        fo = CM(sub2ind(size(CM), other', dna(other)));
        cs = CM(s, 1:nc(s))';
        ok = all(abs(cs - fo) >= req(r)', 2);
        idx = find(ok, 1);
        if isempty(idx)
            idx = 1;
        end
    end
end

function steps = node_step_list(n, given)
% Nick's binary and half-step list, cut below n, with n last; or the
% given list.
if ~isempty(given)
    steps = unique(min(given, n));
    if steps(end) ~= n
        error("retune:gaExpand", "node_steps must end at the node count (%d).", n);
    end
    return
end
base = [1, 2 .^ (1:20); NaN, 1.5 * 2 .^ (1:20)];
base = base(~isnan(base))';
base = unique(base(base < n));
steps = [base, n];
end
