function groups = step2_split_groups_rev1(app, kind, vars)
%step2_split_groups_rev1  Which step 2 columns are listed once in companion CSVs.
%
%   groups = step2_split_groups_rev1(app, kind, vars) returns the groups
%   for write_split_csv_rev1 (matlab_retuning_linkbudget) for a step 2
%   table with columns vars, so repeated values are listed once. Only
%   columns the table has are used.
%
%   kind "pathloss"  run: screen_hash; records: tx/rx serial and type
%                    (one row per record index); type_pairs: rpl_db
%   kind "mag"       type_pairs: pct and mac_method (run: pct when the
%                    table has no type columns). The gain file is
%                    also written with the path loss file as its parent,
%                    so its copied columns aren't repeated.
%
%   Errors: retune:splitGroups (unknown kind).
%
%   Built-ins: ismember, all.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    kind (1, 1) string
    vars (1, :) string
end

none = strings(1, 0);
groups = struct(name={}, keys={}, cols={}, roles={});
switch kind
    case "pathloss"
        if ismember("screen_hash", vars)
            groups(end + 1) = struct(name="run", keys=none, cols="screen_hash", roles=none);
        end
        if all(ismember(["tx_serial", "rx_serial", "tx_type", "rx_type"], vars))
            groups(end + 1) = struct(name="records", keys=none, cols=["serial", "type"], roles=["tx", "rx"]);
        end
        if ismember("rpl_db", vars)
            groups(end + 1) = struct(name="type_pairs", keys=["tx_type", "rx_type"], cols="rpl_db", roles=none);
        end
    case "mag"
        % pct is a per-pair input (pair_inputs), so it's listed by type
        % pair, not once for the run (December 15, 2026).
        by_pair = ["pct", "mac_method"];
        by_pair = by_pair(ismember(by_pair, vars));
        if all(ismember(["tx_type", "rx_type"], vars))
            if ~isempty(by_pair)
                groups(end + 1) = struct(name="type_pairs", keys=["tx_type", "rx_type"], cols=by_pair, roles=none);
            end
        elseif ismember("pct", vars)
            groups(end + 1) = struct(name="run", keys=none, cols="pct", roles=none);
        end
    otherwise
        error("retune:splitGroups", "Unknown step 2 table kind: %s", kind);
end
end
