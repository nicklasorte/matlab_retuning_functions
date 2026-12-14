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
%       a conflict to a random candidate. No crossover (Nick's decision).
%     - When the best score hasn't improved for max_no_change generations,
%       the population doubles, up to max_pop_size; at the largest size the
%       run stops. It also stops at a plan with no conflicts or at
%       max_generations.
%
%   S fields: status ("solved" or "not_solved"), plan_mhz (new frequency
%   per GA column), plan_index (candidate indexes, 1-by-n), n_conflicts
%   (conflicting edges in the best plan), generations, pop_size (at the
%   end), seed.
%
%   Name-value options: pop_size (16), max_pop_size (64), max_no_change
%   (50), max_generations (2000), seed (1; logged in S). Randomness comes
%   from RandStream("mrg32k3a").
%
%   Built-ins: RandStream, randi, sortrows, ga_fitness_rev1 for scoring.
%   The Global Optimization Toolbox's ga isn't available.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    opts.pop_size (1, 1) double {mustBeInteger, mustBePositive} = 16
    opts.max_pop_size (1, 1) double {mustBeInteger, mustBePositive} = 64
    opts.max_no_change (1, 1) double {mustBeInteger, mustBePositive} = 50
    opts.max_generations (1, 1) double {mustBeInteger, mustBePositive} = 2000
    opts.seed (1, 1) double {mustBeInteger, mustBeNonnegative} = 1
end

rs = RandStream("mrg32k3a", Seed=opts.seed);
n = numel(P.moving_nodes);
n_cand = cellfun(@numel, P.candidates_mhz(:))';
if n == 0
    S = struct(status="solved", plan_mhz=zeros(0, 1), plan_index=zeros(1, 0), n_conflicts=0, ...
        generations=0, pop_size=opts.pop_size, seed=opts.seed);
    return
end
pop_size = opts.pop_size;
pop = draw(rs, n_cand, pop_size);
best = Inf;
stall = 0;
gen = 0;
while gen < opts.max_generations
    gen = gen + 1;
    [~, n_conf] = ga_fitness_rev1([], P, pop);
    score = sum(n_conf, 2);
    [score, order] = sort(score);
    pop = pop(order, :);
    n_conf = n_conf(order, :);
    if score(1) == 0
        best = 0;
        break
    end
    if score(1) < best
        best = score(1);
        stall = 0;
    else
        stall = stall + 1;
    end
    if stall >= opts.max_no_change
        if pop_size >= opts.max_pop_size
            break
        end
        pop_size = min(2 * pop_size, opts.max_pop_size);
        stall = 0;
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
        for k = pick
            kid(k) = randi(rs, n_cand(k));
        end
        kids(c, :) = kid;
    end
    pop = [parents; kids];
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
