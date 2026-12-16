function s = combine_screens_rev1(app, screens)
%combine_screens_rev1  Union of smooth-earth screens for several link budget cases.
%
%   s = combine_screens_rev1(app, screens) takes screens (cell of tables
%   from smooth_earth_screen_rev1 for the same pair list, one per distinct
%   I/N and ITM reliability) and returns the first with:
%     within_se    inside any screen (so one terrain run covers every case)
%     rpl_db       the largest (the most demanding required path loss)
%     se_loss_db   the smallest smooth-earth loss
%     se_limit_km  the largest limit (NaN only where every screen has NaN)
%   so the dropped-pair check is as strict as the strictest case.
%
%   Errors: retune:linkBudgetCases (screens not on the same tx, rx rows).
%
%   Built-ins: max and min with "omitnan", any.
arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    screens (1, :) cell {mustBeNonempty}
end
s = screens{1};
n = numel(screens);
w = false(height(s), n); r = NaN(height(s), n); e = NaN(height(s), n); l = NaN(height(s), n);
for k = 1:n
    t = screens{k};
    if height(t) ~= height(s) || ~isequal(t.tx, s.tx) || ~isequal(t.rx, s.rx)
        error("retune:linkBudgetCases", "Screen %d isn't on the same pairs as screen 1.", k);
    end
    w(:, k) = logical(t.within_se); r(:, k) = t.rpl_db; e(:, k) = t.se_loss_db; l(:, k) = t.se_limit_km;
end
s.within_se = any(w, 2);
s.rpl_db = max(r, [], 2);
s.se_loss_db = min(e, [], 2);
s.se_limit_km = max(l, [], 2, "omitnan");
end
