function S = ga_solve_rev1(app, P, opts)
%ga_solve_rev1  Genetic algorithm on a frequency-plan problem (fallback for the exact search).
%
%   S = ga_solve_rev1(app, P) searches for a plan that clears every GA edge
%   of P (build_ga_problem_rev1 or build_staged_problem_rev1). Use it for a
%   group of radars too big for solve_exact_rev1 (Nick, December 14, 2026:
%   exact search first, GA as the fallback).
%
%   Method, close to Nick's MATLAB GA without its bookkeeping:
%     - Plans are rows of candidate indexes, one column per moving radar.
%       The start is uniform over each radar's candidates.
%     - Score: total conflicting edges (ga_fitness_rev1), fewest first.
%     - Each generation keeps the better half (elitism) and fills the rest
%       with mutated copies: each copy reassigns 1 to 3 radars that are in
%       a conflict. A reassigned radar takes a candidate with the fewest
%       conflicts against the rest of the plan (ties at random) with
%       probability 1 - explore, otherwise a random candidate
%       (min-conflicts repair). No crossover (Nick's decision).
%     - When the best score hasn't improved for max_no_change generations,
%       the population doubles, up to max_pop_size; at the largest size
%       the best plan is kept and the rest restart from random plans. The
%       run stops at a plan with no conflicts or at max_generations.
%
%   S fields: status ("solved" or "not_solved"), plan_mhz (new frequency
%   per GA column), plan_index (candidate indexes, 1-by-n), n_conflicts
%   (conflicting edges in the best plan), generations, pop_size (at the
%   end), seed.
%
%   Name-value options: pop_size (16), max_pop_size (64), max_no_change
%   (50), max_generations (2000), seed (1; logged in S), explore (0.2,
%   chance of a random reassignment). Randomness comes
%   from RandStream("mrg32k3a").
%
%   Scoring gives the counts of ga_fitness_rev1 (conflicting edges per
%   radar) with less work: conflicts against nodes that don't move are
%   counted once per radar and candidate before the first generation, so a
%   generation scores only the edges between two moving radars, and only
%   for the new copies (the kept half already has its counts). The random
%   draws and their order are unchanged, so a seed gives the same plan as
%   before.
%
%   Built-ins: RandStream, randi, sort, sparse products and implicit
%   expansion for scoring. The Global Optimization Toolbox's ga isn't
%   available.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    opts.pop_size (1, 1) double {mustBeInteger, mustBePositive} = 16
    opts.max_pop_size (1, 1) double {mustBeInteger, mustBePositive} = 64
    opts.max_no_change (1, 1) double {mustBeInteger, mustBePositive} = 50
    opts.max_generations (1, 1) double {mustBeInteger, mustBePositive} = 2000
    opts.seed (1, 1) double {mustBeInteger, mustBeNonnegative} = 1
    opts.explore (1, 1) double {mustBeInRange(opts.explore, 0, 1)} = 0.2
end

rs = RandStream("mrg32k3a", Seed=opts.seed);
n = numel(P.moving_nodes);
n_cand = cellfun(@numel, P.candidates_mhz(:))';
if n == 0
    S = struct(status="solved", plan_mhz=zeros(0, 1), plan_index=zeros(1, 0), n_conflicts=0, ...
        generations=0, pop_size=opts.pop_size, seed=opts.seed);
    return
end
% Candidates as one matrix (row per radar, NaN past the end of a list).
max_c = max(n_cand);
CM = NaN(n, max_c);
for k = 1:n    % pad each list; built-ins considered: lists differ in length
    CM(k, 1:n_cand(k)) = P.candidates_mhz{k};
end
% Edges by kind: radar to a node that doesn't move, and radar to radar.
col_of = zeros(P.n_nodes, 1);
col_of(P.moving_nodes) = 1:n;
E = P.edges;
ca = col_of(E.node_a);
cb = col_of(E.node_b);
F0 = P.fixed_freq_mhz(:);
one = xor(ca > 0, cb > 0);                      % one moving end
col1 = max(ca(one), cb(one));                   % its column
other = E.node_a(one) .* (ca(one) == 0) + E.node_b(one) .* (cb(one) == 0);
f_other = F0(other);
r_one = E.required_mhz(one);
T = zeros(n, max_c);                            % conflicts with fixed nodes per radar and candidate
[col1, order] = sort(col1);
f_other = f_other(order);
r_one = r_one(order);
first = [find([true; diff(col1) ~= 0]); numel(col1) + 1];
if isempty(col1)
    first = 1;                                  % no edge to a fixed node: nothing to count
end
for q = 1:numel(first) - 1    % one radar's fixed neighbors at a time; built-ins considered: accumarray over a full radar-by-candidate-by-edge array is larger than the loop
    rows = first(q):first(q + 1) - 1;
    k = col1(rows(1));
    T(k, :) = sum(abs(CM(k, :) - f_other(rows)) < r_one(rows), 1);
end
two = ca > 0 & cb > 0;                          % both ends move
ea = ca(two);
eb = cb(two);
er = E.required_mhz(two);
ne = numel(ea);
inc = sparse([1:ne, 1:ne]', [ea; eb], 1, ne, n);
m_from = [ea; eb];                              % radar-to-radar neighbor lists
m_to = [eb; ea];
m_req = [er; er];
[m_from, order] = sort(m_from);
m_to = m_to(order);
m_req = m_req(order);
per = accumarray(m_from, 1, [n, 1]);
m_nbr = mat2cell(m_to, per, 1);
m_sep = mat2cell(m_req, per, 1);
has_edge = (accumarray(col1, 1, [n, 1]) + per) > 0;
M = struct(CM=CM, T=T, ea=ea, eb=eb, er=er, inc=inc, n=n);

pop_size = opts.pop_size;
pop = draw(rs, n_cand, pop_size);
n_conf = score(pop, M);
best = Inf;
stall = 0;
gen = 0;
while gen < opts.max_generations
    gen = gen + 1;
    score_k = sum(n_conf, 2);
    [score_k, order] = sort(score_k);
    pop = pop(order, :);
    n_conf = n_conf(order, :);
    if score_k(1) == 0
        best = 0;
        break
    end
    if score_k(1) < best
        best = score_k(1);
        stall = 0;
    else
        stall = stall + 1;
    end
    if stall >= opts.max_no_change
        stall = 0;
        if pop_size >= opts.max_pop_size
            % Stuck at the largest size: keep the best plan and restart the
            % rest from fresh random plans (the old GA had no way out).
            pop = [pop(1, :); draw(rs, n_cand, pop_size - 1)];
            n_conf = [n_conf(1, :); score(pop(2:end, :), M)];
            continue
        end
        pop_size = min(2 * pop_size, opts.max_pop_size);
    end
    % Keep the better half; mutated copies of it fill the rest.
    keep = max(1, floor(pop_size / 2));
    parents = pop(1:keep, :);
    conf = n_conf(1:keep, :) > 0;
    n_child = pop_size - keep;
    kids = zeros(n_child, n);
    for c = 1:n_child    % one copy at a time; built-ins considered: vectorizing the 1-3 picks per copy gains little at these sizes
        p = randi(rs, keep);
        kid = parents(p, :);
        cols = find(conf(p, :));
        if isempty(cols)
            cols = 1:n;
        end
        m = min(numel(cols), randi(rs, 3));
        pick = cols(randperm(rs, numel(cols), m));
        fk = CM((1:n) + (kid - 1) * n);         % the copy's frequencies, one per radar
        for k = pick
            if rand(rs) < opts.explore || ~has_edge(k)
                kid(k) = randi(rs, n_cand(k));
            else
                nk = n_cand(k);
                bad = T(k, 1:nk)' + sum(abs(CM(k, 1:nk)' - reshape(fk(m_nbr{k}), 1, [])) < m_sep{k}', 2);
                best_c = find(bad == min(bad));
                kid(k) = best_c(randi(rs, numel(best_c)));
            end
            fk(k) = CM(k, kid(k));
        end
        kids(c, :) = kid;
    end
    pop = [parents; kids];
    n_conf = [n_conf(1:keep, :); score(kids, M)];
end
plan_index = pop(1, :);
plan_mhz = zeros(n, 1);
for k = 1:n
    plan_mhz(k) = P.candidates_mhz{k}(plan_index(k));
end
F = P.fixed_freq_mhz(:);
F(P.moving_nodes) = plan_mhz;
nc = nnz(abs(F(P.edges.node_a) - F(P.edges.node_b)) < P.edges.required_mhz);    % conflicting edges
if ~isfinite(best) || best > 0
    status = "not_solved";
else
    status = "solved";
end
S = struct(status=status, plan_mhz=plan_mhz, plan_index=plan_index, n_conflicts=nc, ...
    generations=gen, pop_size=pop_size, seed=opts.seed);
end

function pop = draw(rs, n_cand, m)
pop = zeros(m, numel(n_cand));
for k = 1:numel(n_cand)
    pop(:, k) = randi(rs, n_cand(k), m, 1);
end
end

function n_conf = score(pop, M)
% Conflicting edges per radar for each plan in pop: the n_conf of
% ga_fitness_rev1. Fixed-node conflicts come from the table M.T; edges
% between two moving radars are tested here.
lin = (1:M.n) + (pop - 1) * M.n;                % plan-by-radar indexes into the candidate matrix
n_conf = reshape(M.T(lin), size(pop));
if ~isempty(M.ea)
    F = reshape(M.CM(lin), size(pop));
    viol = abs(F(:, M.ea) - F(:, M.eb)) < M.er';
    n_conf = n_conf + full(double(viol) * M.inc);
end
end
