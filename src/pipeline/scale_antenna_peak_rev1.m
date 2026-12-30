function ant = scale_antenna_peak_rev1(ant, peak_dbi)
%scale_antenna_peak_rev1  The same antenna with another peak gain; its far sidelobes keep their gain in dBi.
%
%   ant is an antenna for gain_dist_table_rev1 (mutual_antenna_gain) with
%   g_max_dBi, csc2_floor_dB, and floor_dB. The beamwidths and the shape of
%   the main beam and near sidelobes, relative to the peak, don't change,
%   so they move with the peak. The two floors are relative to the peak, so
%   they change by the difference: the floor stays at the same dBi.
%
%   Errors: retune:gainModel (a field is missing, or the floor would reach
%   the peak).
%
%   Built-ins: isfield; no built-in changes an antenna pattern's peak only.

arguments
    ant (1, 1) struct
    peak_dbi (1, 1) double {mustBeFinite}
end

need = ["g_max_dBi", "csc2_floor_dB", "floor_dB"];
if ~all(isfield(ant, need))
    error("retune:gainModel", "The antenna needs the fields %s.", strjoin(need, ", "));
end
drop_db = ant.g_max_dBi - peak_dbi;
ant.g_max_dBi = peak_dbi;
ant.csc2_floor_dB = ant.csc2_floor_dB + drop_db;
ant.floor_dB = ant.floor_dB + drop_db;
if ant.csc2_floor_dB >= 0 || ant.floor_dB >= 0
    error("retune:gainModel", "A %.1f dBi peak is at or below the antenna's far sidelobes.", peak_dbi);
end
end
