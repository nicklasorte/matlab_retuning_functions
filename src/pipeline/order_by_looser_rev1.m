function SC = order_by_looser_rev1(app, SC)
%order_by_looser_rev1  Scenario rows with each one after its looser neighbor.
%
%   SC = order_by_looser_rev1(app, SC) reorders a scenarios table (columns
%   scenario and looser, "" for none); otherwise the sheet order stays.
%
%   Errors: retune:scenarios (a looser name not in the sheet, a scenario
%   that names itself, a cycle).
%
%   Built-ins: digraph and toposort considered; a stable loop keeps the
%   sheet order where the graph allows it.
arguments
    app %#ok<INUSA> headless-first signature
    SC table
end
names = SC.scenario;
bad = SC.looser ~= "" & ~ismember(SC.looser, names);
if any(bad)
    error("retune:scenarios", "looser names a scenario not in the sheet: %s", strjoin(SC.looser(bad), ", "));
end
if any(SC.looser == names)
    error("retune:scenarios", "A scenario can't be its own looser neighbor.");
end
placed = false(height(SC), 1);
order = zeros(0, 1);
while ~all(placed)
    progress = false;
    for k = find(~placed)'
        if SC.looser(k) == "" || placed(names == SC.looser(k))
            order(end + 1) = k; %#ok<AGROW>
            placed(k) = true;
            progress = true;
            break
        end
    end
    if ~progress
        error("retune:scenarios", "The looser neighbors form a cycle: %s", strjoin(names(~placed), ", "));
    end
end
SC = SC(order, :);
end
