function lb = scenario_link_budget_rev1(app, lb, adj)
%scenario_link_budget_rev1  A scenario's own ceiling and added margin on the link budget rows.
%
%   lb = scenario_link_budget_rev1(app, lb, adj) returns the link budget
%   table lb (one row per directed pair with a required separation above
%   0 MHz) with delta_f_required_mhz changed for one scenario:
%
%   adj.ceiling_mhz (NaN: keep the link budget's own ceiling): a row the
%     link budget capped at its ceiling (capped_at_ceiling) gets its
%     calculated separation (delta_f_calculated_mhz; adj.no_working_mhz
%     when the separation search found none), then today's separation
%     (delta_f_current_mhz) when the link budget also capped it there
%     (capped_at_gmf), then the scenario's ceiling: min(calculated,
%     today's, ceiling). Every other row keeps its value, at most the
%     ceiling.
%   adj.add_mhz (0: none): added to every row above 0 MHz after the
%     ceiling.
%
%   Caps the CP-SAT problem applies later (gmf_cap) still apply.
%
%   Errors: retune:scenarios (missing columns or settings).
%
%   Built-ins: min, ismember (the same rule as the earlier scenario
%   harness, moved onto the link budget rows).
arguments (Input)
    app %#ok<INUSA> headless-first signature
    lb table
    adj (1, 1) struct
end
arguments (Output)
    lb {must_be_separation_table_rev1(lb, "delta_f_required_mhz")}
end
ceil_mhz = field_or(adj, "ceiling_mhz", NaN);
add_mhz = field_or(adj, "add_mhz", 0);
if ~isfinite(add_mhz) || add_mhz < 0
    error("retune:scenarios", "add_mhz must be a number at least 0.");
end
r = double(lb.delta_f_required_mhz);
if ~isnan(ceil_mhz)
    need = ["delta_f_calculated_mhz", "delta_f_current_mhz", "capped_at_ceiling", "capped_at_gmf"];
    if ~all(ismember(need, string(lb.Properties.VariableNames)))
        error("retune:scenarios", "A scenario ceiling needs link budget columns %s.", strjoin(need, ", "));
    end
    no_working = field_or(adj, "no_working_mhz", NaN);
    flag = @(v) ismember(lower(strtrim(string(v))), ["true", "1"]);
    cap_ceil = flag(lb.capped_at_ceiling);
    cap_gmf = flag(lb.capped_at_gmf);
    calc = double(lb.delta_f_calculated_mhz);
    bad = cap_ceil & ~isfinite(calc);
    if any(bad) && ~isfinite(no_working)
        error("retune:scenarios", "%d rows have no working separation; set no_working_separation_mhz.", nnz(bad));
    end
    calc(bad) = no_working;
    r(cap_ceil) = calc(cap_ceil);
    both = cap_ceil & cap_gmf;
    today = double(lb.delta_f_current_mhz);
    r(both) = min(r(both), today(both));
    r = min(r, ceil_mhz);
end
pos = r > 0;
r(pos) = r(pos) + add_mhz;
lb.delta_f_required_mhz = r;
end

function v = field_or(s, f, d)
v = d;
if isfield(s, f) && ~isempty(s.(f))
    v = double(s.(f));
end
end
