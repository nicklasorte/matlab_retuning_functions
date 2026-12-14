function keep = ga_select_rev1(app, pop, lead, fit)
%ga_select_rev1  Drop duplicate plans, then rank, as Nick's GA does.
%
%   keep = ga_select_rev1(app, pop, lead, fit) returns row indexes of pop
%   in the order the next generation uses them (the caller keeps the first
%   pop_size). It reproduces sort_simple_dna_weight_rev2:
%     1. duplicates (the same candidate on every node) are dropped, keeping
%        the first occurrence, in input order;
%     2. rows are sorted by lead (nodes before the first conflict in node
%        order), highest first, then by fitness, highest first. Ties keep
%        input order (stable sort).
%
%   pop   pop-by-n candidate indexes
%   lead  pop-by-1 lead count; fit  pop-by-1 fitness
%
%   Built-ins: unique with "rows" and "stable", sortrows (stable).

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    pop (:, :) double
    lead (:, 1) double
    fit (:, 1) double
end

if numel(lead) ~= size(pop, 1) || numel(fit) ~= size(pop, 1)
    error("retune:gaSelect", "lead and fit need one value per population row (%d).", size(pop, 1));
end
[~, uni] = unique(pop, "rows", "stable");
[~, srt] = sortrows([-lead(uni), -fit(uni)]);
keep = uni(srt);
end
