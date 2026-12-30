function [key, peak_dbi] = split_gain_model_rev1(model)
%split_gain_model_rev1  Antenna model name and optional peak gain: "asr11@31" is asr11 with a 31 dBi peak.
%
%   peak_dbi is NaN without "@". "nexrad" takes no peak: its patterns have
%   their own.
%
%   Errors: retune:gainModel.
%
%   Built-ins: extractBefore, extractAfter, str2double.

arguments
    model (1, 1) string
end

key = strtrim(model);
peak_dbi = NaN;
if contains(model, "@")
    key = strtrim(extractBefore(model, "@"));
    peak_dbi = str2double(extractAfter(model, "@"));
    if ~isfinite(peak_dbi) || key == "" || key == "nexrad"
        error("retune:gainModel", "Antenna model %s: give an ATC radar model and a peak gain in dBi, for example asr11@31.", model);
    end
end
end
