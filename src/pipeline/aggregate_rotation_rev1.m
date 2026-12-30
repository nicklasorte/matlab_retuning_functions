function [R, P, D] = aggregate_rotation_rev1(app, links, antennas, opts)
%aggregate_rotation_rev1  Aggregate I/N at each receiving radar while its antenna turns.
%
%   [R, P, D] = aggregate_rotation_rev1(app, links, antennas, Name=Value)
%   replaces a fixed coupling for each pair with one pointing of the
%   receiving antenna at a time. In each Monte Carlo draw, every
%   interfering antenna gets its own pointing and the receiving antenna
%   sweeps the full circle. At each azimuth, the interference of every
%   other radar is added in linear units:
%
%     I/N = 10*log10(sum(10^((base_db + G_tx + G_rx) / 10)))
%
%   G_rx is the receiving antenna's gain toward each interferer from its one
%   pointing. G_tx depends on how the two antennas turn:
%     both in step   the interferer turns with the receiver. When one points
%                    at the other, the other points in_step_offset_deg away
%                    from the line between them, on either side. Each draw
%                    takes an offset for each interferer, uniform in that range
%     otherwise      the interferer's azimuth is uniform over the circle in
%                    each draw and held while the receiver sweeps
%   A radar with several beam tilts takes one tilt per draw, by its share of
%   the time.
%
%   links     table, one row per interferer and receiver:
%               rx, tx_id      whole numbers; the interferer's number sets its draws
%               tx_type, rx_type
%               az_rx_deg      bearing of the interferer from the receiver
%               az_tx_deg      bearing of the receiver from the interferer.
%                              Not used: only angles from the line matter
%               elev_tx_deg, elev_rx_deg   takeoff angle at each end
%               base_db        I/N with 0 dBi of coupling, FDR included
%               not_together   optional: of the interferers with one value
%                              here ("" for none), only the one with the
%                              largest base_db counts
%   antennas  table: type, ant (cell; model for prepare_fn), tilt_deg and
%             tilt_weight (cells; the weights add to 1), in_step (logical)
%
%   Name-value options:
%     level_db            aggregate I/N level, dB
%     num_draws           Monte Carlo draws (500)
%     az_step_deg         azimuth step of the sweep (0.2); bearings are
%                         rounded to it
%     in_step_offset_deg  [lo hi] ([90 180])
%     draw_fn             u = draw_fn(rx, variable, iterations, id): uniform
%                         numbers from 0 to 1, one row per id. variable 1 is
%                         the azimuth or offset, 2 the interferer's tilt, 3
%                         the receiver's tilt (id 1). For example
%                         mc_draw_uniform_rev1 of matlab_aggregate
%     gain_fn, prepare_fn antenna functions (mutual_antenna_gain)
%     profile_step_deg    azimuth step of P (10)
%     workers             parfor workers (0)
%
%   R  one row per receiver: rx, n_interferers, share_above (share of time
%      above level_db), p50_db, p90_db, p99_db, p999_db (aggregate I/N not
%      passed for that share of time), max_db, sweep_max_median_db and
%      sweep_max_p95_db (over the draws, the largest value in one sweep),
%      worst_azimuth_deg (the azimuth with the largest share above the level;
%      with no time above it, the azimuth with the largest median)
%   P  aggregate against the receiver's azimuth, at the grid azimuth of each
%      profile step: rx, azimuth_deg, median_db, share_above
%
%   D  cell, one per row of R: the aggregate I/N (dB) of every azimuth (rows,
%      from 0 degrees by az_step_deg) and draw (columns). Ask for it only
%      for a few receivers
%
%   Errors: retune:aggregateRotation.
%
%   Built-ins: matrix multiply for the sum, prctile, discretize, parfor.
arguments
    app %#ok<INUSA> headless-first signature
    links table
    antennas table
    opts.level_db (1, 1) double
    opts.num_draws (1, 1) double {mustBeInteger, mustBePositive} = 500
    opts.az_step_deg (1, 1) double {mustBePositive} = 0.2
    opts.in_step_offset_deg (1, 2) double = [90 180]
    opts.draw_fn (1, 1) function_handle
    opts.gain_fn (1, 1) function_handle = @antenna_gain_rev1
    opts.prepare_fn (1, 1) function_handle = @antenna_prepare_rev1
    opts.profile_step_deg (1, 1) double {mustBePositive} = 10
    opts.workers (1, 1) double = 0
end
cols = ["rx", "tx_id", "tx_type", "rx_type", "az_rx_deg", "elev_tx_deg", "elev_rx_deg", "base_db"];
miss = setdiff(cols, string(links.Properties.VariableNames), "stable");
if ~isempty(miss)
    error("retune:aggregateRotation", "The links table needs columns %s.", strjoin(miss, ", "));
elseif ~isfield(opts, "level_db") || ~isfield(opts, "draw_fn")
    error("retune:aggregateRotation", "Give level_db and draw_fn.");
end
x = [links.az_rx_deg, links.elev_tx_deg, links.elev_rx_deg, links.base_db];
if any(~isfinite(x), "all")
    error("retune:aggregateRotation", "%d links have no bearing, takeoff angle or base_db.", nnz(any(~isfinite(x), 2)));
end
[a, links.kt] = ismember(string(links.tx_type), string(antennas.type));
[b, links.kr] = ismember(string(links.rx_type), string(antennas.type));
if ~all(a & b)
    error("retune:aggregateRotation", "No antenna for a radar type in %d links.", nnz(~(a & b)));
end
n = round(360/opts.az_step_deg);
if abs(n*opts.az_step_deg - 360) > 1e-9 || abs(rem(opts.profile_step_deg/opts.az_step_deg + 1e-9, 1)) > 1e-6
    error("retune:aggregateRotation", "az_step_deg must divide 360 and profile_step_deg.");
end
if ismember("not_together", string(links.Properties.VariableNames))
    g = strtrim(fillmissing(string(links.not_together), "constant", ""));
    t = find(g ~= "");
    [~, o] = sort(links.base_db(t), "descend");
    t = t(o);
    [~, first] = unique([string(links.rx(t)), g(t)], "rows", "stable");
    drop = t(setdiff(1:numel(t), first));
    links(drop, :) = [];
end
A = table2struct(antennas);
for k = 1:numel(A)
    A(k).prep = opts.prepare_fn(A(k).ant);
    if abs(sum(A(k).tilt_weight) - 1) > 1e-6
        error("retune:aggregateRotation", "The tilt weights of %s don't add to 1.", string(A(k).type));
    end
end

rx = unique(links.rx);
part = cell(numel(rx), 1);
for k = 1:numel(rx)
    part{k} = links(links.rx == rx(k), :);
end
R = cell(numel(rx), 1);
P = cell(numel(rx), 1);
D = cell(numel(rx), 1);
keep = nargout > 2;
parfor (k = 1:numel(rx), opts.workers)
    [R{k}, P{k}, S] = one_receiver(rx(k), part{k}, A, n, opts);
    if keep
        D{k} = S;
    end
end
R = vertcat(R{:});
P = vertcat(P{:});
end

function [R, P, S] = one_receiver(rx, L, A, n, o)
% Aggregate of one receiver: n azimuths by num_draws draws.
step = 360/n;
J = o.num_draws;
its = 1:J;
rel = (0:n - 1)'*step;                                    % angle from the beam axis, clockwise
at = mod(round(L.az_rx_deg/step), n);                     % interferer's bearing on the grid
u = o.draw_fn(rx, 1, its, L.tx_id);
ut = o.draw_fn(rx, 2, its, L.tx_id);
Ar = A(L.kr(1));
kr = pick(Ar.tilt_weight, o.draw_fn(rx, 3, its, 1));      % the receiver's tilt in each draw
S = zeros(n, J);
used = unique(kr);
az = (0:n - 1)';
in_step = [A(L.kt).in_step]' & Ar.in_step;
Gt = cell(height(L), 1);                                  % interferer's gain, by angle from its beam axis and tilt
for t = unique(L.kt)'
    r = find(L.kt == t);
    g = gains(A(t), rel, L.elev_tx_deg(r)', 1:numel(A(t).tilt_deg), o);
    for q = 1:numel(r)
        Gt{r(q)} = 10.^(reshape(g(:, q, :), n, [])/10);
    end
end
for m = used(:)'
    j = find(kr == m);
    Gr = gains(Ar, rel, L.elev_rx_deg', m, o);
    % The receiver at azimuth az sees interferer i at angle at(i) - az.
    row = mod(at' - az, n) + 1;
    W = 10.^((Gr(row + n*(0:height(L) - 1)) + L.base_db')/10);
    % Interferers that turn on their own: one gain for the whole sweep.
    f = find(~in_step);
    if ~isempty(f)
        T = zeros(numel(f), numel(j));
        for q = 1:numel(f)
            Aq = A(L.kt(f(q)));
            c = pick(Aq.tilt_weight, ut(f(q), j));
            T(q, :) = Gt{f(q)}(mod(floor(u(f(q), j)*n), n) + 1 + n*(c - 1));
        end
        S(:, j) = S(:, j) + W(:, f)*T;
    end
    % Interferers in step: the angle from their axis to the receiver moves
    % with the sweep. When the receiver points at them it is the offset.
    for i = find(in_step)'
        lo = o.in_step_offset_deg(1);
        wide = o.in_step_offset_deg(2) - lo;
        v = 2*u(i, j) - 1;
        off = round(sign(v + (v == 0)).*(lo + wide*abs(v))/step);
        c = pick(A(L.kt(i)).tilt_weight, ut(i, j));
        idx = mod(at(i) - az - off, n) + 1 + n*(c - 1);
        S(:, j) = S(:, j) + W(:, i).*Gt{i}(idx);
    end
end
S = 10*log10(S);
above = S > o.level_db + 1e-9;
q = prctile(S(:), [50 90 99 99.9]);
top = max(S, [], 1);
share = mean(above, 2);
if any(share)
    [~, w] = max(share);
else
    [~, w] = max(median(S, 2));
end
R = table(rx, height(L), mean(above, "all"), q(1), q(2), q(3), q(4), max(top), median(top), prctile(top, 95), (w - 1)*step, ...
    VariableNames=["rx", "n_interferers", "share_above", "p50_db", "p90_db", "p99_db", "p999_db", "max_db", ...
    "sweep_max_median_db", "sweep_max_p95_db", "worst_azimuth_deg"]);
w = (1:round(o.profile_step_deg/step):n)';
P = table(repmat(rx, numel(w), 1), round((w - 1)*step, 6), median(S(w, :), 2), share(w), ...
    VariableNames=["rx", "azimuth_deg", "median_db", "share_above"]);
end

function g = gains(A, rel, el, tilts, o)
% Gain (dBi) at each angle from the beam axis (rows), takeoff angle
% (columns) and tilt (pages).
n = numel(rel);
g = zeros(n, numel(el), numel(tilts));
[e, ~, back] = unique(el);
for k = 1:numel(tilts)
    st = struct(mech_az=-rel, tilt=A.tilt_deg(tilts(k))*ones(n, 1), steer_az=zeros(n, 1), steer_el=zeros(n, 1));
    x = o.gain_fn(A.prep, 0, reshape(e, 1, []), st);
    g(:, :, k) = x(:, back);
end
end

function k = pick(weight, u)
% The tilt whose share of the time holds each uniform draw.
edges = [0; cumsum(weight(:))];
edges(end) = Inf;
k = discretize(u, edges);
end
