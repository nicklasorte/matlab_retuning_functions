function pop = ga_seed_rev1(app, O, pop_size, stream)
%ga_seed_rev1  Starting population: each node from the top half of its candidates.
%
%   pop = ga_seed_rev1(app, O, pop_size, stream) draws pop_size plans. For
%   each node k (O from ga_order_rev1, candidates high to low), the index
%   is uniform on 1:ceil(numel(O.cand{k})/2), the top half, as Nick's GA
%   does (topfreqrand_rev11, init block). Fixed radars and ghosts have one
%   candidate, so their index is always 1.
%
%   pop is pop_size-by-O.n, indexes into O.cand. stream is a RandStream
%   (mrg32k3a with a logged seed); the old code's global rng is not used.
%
%   Built-ins: randi with a RandStream.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    O (1, 1) struct
    pop_size (1, 1) double {mustBeInteger, mustBePositive}
    stream (1, 1) RandStream
end

top = ceil(cellfun(@numel, O.cand) / 2);
pop = zeros(pop_size, O.n);
for k = 1:O.n    % one top-half size per node; built-ins considered: randi takes one upper bound per call
    pop(:, k) = randi(stream, top(k), pop_size, 1);
end
end
