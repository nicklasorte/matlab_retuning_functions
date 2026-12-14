function [el_range_deg, el_grid_deg] = retune_gain_grid_rev1(p, step_deg, pad_deg)
%retune_gain_grid_rev1  Gain-table elevation grid from a path loss table's takeoff angles.
%
%   [el_range_deg, el_grid_deg] = retune_gain_grid_rev1(p, step_deg,
%   pad_deg) takes the takeoff angles of the ITM and free-space pairs
%   inside the screen (p.category, p.within_se, p.elev_tx_deg,
%   p.elev_rx_deg), pads the range by pad_deg, and snaps it outward to
%   multiples of step_deg. The gain and synchronized-gain steps use the same
%   grid, so they share cached gain tables.
%
%   Built-ins: floor, ceil, colon.

arguments
    p table
    step_deg (1, 1) double {mustBePositive}
    pad_deg (1, 1) double {mustBeNonnegative}
end

need = ismember(p.category, ["itm", "free_space"]) & p.within_se == 1;
el = [p.elev_tx_deg(need); p.elev_rx_deg(need)];
if isempty(el)
    error("retune:gainInputs", "No ITM or free-space pairs inside the screen.");
end
el_range_deg = [step_deg*floor((min(el) - pad_deg)/step_deg), step_deg*ceil((max(el) + pad_deg)/step_deg)];
el_grid_deg = el_range_deg(1):step_deg:el_range_deg(2);
end
