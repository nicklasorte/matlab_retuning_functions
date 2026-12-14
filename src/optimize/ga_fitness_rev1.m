function [fit, n_conf] = ga_fitness_rev1(app, P, pop)
%ga_fitness_rev1  Vectorized fitness of a population of frequency plans.
%
%   [fit, n_conf] = ga_fitness_rev1(app, P, pop) scores each row of pop
%   (pop_size-by-n_moving indices into P.candidates_mhz, one column per
%   moving radar) against every GA edge of P (build_ga_problem_rev1): an
%   edge conflicts when |f_a - f_b| < required separation (exactly equal is
%   clear). n_conf(i, k) is the number of conflicting edges at moving radar
%   k in plan i; fit(i) is the number of moving radars with no conflict,
%   the MATLAB GA's fitness. Fixed-only pairs are not scored.
%
%   Built-ins: implicit expansion, sparse matrix product (conflicts per
%   column), sum.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    P (1, 1) struct
    pop (:, :) double {mustBeInteger, mustBePositive}
end

n_mov = numel(P.moving_nodes);
if size(pop, 2) ~= n_mov
    error("retune:gaFitness", "pop has %d columns; the problem has %d moving radars.", size(pop, 2), n_mov);
end
n_pop = size(pop, 1);
F = repmat(P.fixed_freq_mhz', n_pop, 1);
for k = 1:n_mov    % one candidate vector per radar; built-ins considered: cellfun indexing builds the same matrix more slowly
    c = P.candidates_mhz{k};
    if any(pop(:, k) > numel(c))
        error("retune:gaFitness", "pop column %d points past radar's %d candidates.", k, numel(c));
    end
    F(:, P.moving_nodes(k)) = c(pop(:, k));
end
E = P.edges;
viol = abs(F(:, E.node_a) - F(:, E.node_b)) < E.required_mhz';
n_conf = full(double(viol) * (P.inc_a + P.inc_b));
fit = sum(n_conf == 0, 2);
end
