function s = plan_exempt_pairs_rev1(app, rows)
%plan_exempt_pairs_rev1  Pairs a plan check leaves out because both records stay, and that are closer than asked.
%
%   s = plan_exempt_pairs_rev1(app, rows) reads the rows table of
%   check_plan_switch_order_rev1. That check doesn't count a pair whose two
%   records both stay on today's frequencies, because the plan can't change
%   it, so "0 failing" doesn't cover those pairs. s reports them:
%     n          record pairs (either direction) with both records staying
%                and closer than the separation given
%     worst_mhz  the largest shortfall in MHz (0 with none)
%     text       one line for a run summary
%
%   Built-ins: unique, sort.
arguments
    app %#ok<INUSA> headless-first signature
    rows table
end
short = rows(rows.fixed_only & rows.margin_mhz < 0, :);
pairs = unique(sort([string(short.tx), string(short.rx)], 2), "rows");
s = struct(n=0, worst_mhz=0, text="");
if height(short) > 0
    s.n = size(pairs, 1);
    s.worst_mhz = -min(short.margin_mhz);
end
s.text = sprintf("pairs the separation check leaves out (both records stay on today's frequencies) and that are closer than the separation given: %d", s.n);
if s.n > 0
    s.text = s.text + sprintf(", by up to %g MHz", s.worst_mhz);
end
end
