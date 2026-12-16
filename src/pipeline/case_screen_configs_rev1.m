function [cfgs, idx] = case_screen_configs_rev1(app, cfg, cases)
%case_screen_configs_rev1  Link budget configuration for each distinct case screen.
%
%   [cfgs, idx] = case_screen_configs_rev1(app, cfg, cases) returns one
%   configuration for each distinct (in_db, itm_reliability_pct) in cases,
%   in first-seen order, and idx, the screen of each case (height(cases)
%   by 1). A finite in_db sets every pair's I/N; NaN keeps the pair
%   inputs. cfg isn't changed.
%
%   cfg    configuration from load_link_budget_config_rev1 (pairs.in_db,
%          settings.itm_reliability_pct)
%   cases  table with in_db and itm_reliability_pct
%
%   Built-ins: compose, unique.
arguments
    app %#ok<INUSA> headless-first signature
    cfg (1, 1) struct
    cases table
end
key = compose("%.15g|%.15g", cases.in_db(:), cases.itm_reliability_pct(:));
[~, iu, idx] = unique(key, "stable");
cfgs = cell(1, numel(iu));
for k = 1:numel(iu)
    c = cfg;
    if isfinite(cases.in_db(iu(k)))
        c.pairs.in_db(:) = cases.in_db(iu(k));
    end
    c.settings.itm_reliability_pct = cases.itm_reliability_pct(iu(k));
    cfgs{k} = c;
end
end
