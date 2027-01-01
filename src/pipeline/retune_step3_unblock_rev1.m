function run_dir = retune_step3_unblock_rev1(app, opts)
%retune_step3_unblock_rev1  Step 3: what would free each stuck radar in one phase.
%
%   run_dir = retune_step3_unblock_rev1(app, lb_file=..., gmf_file=...,
%   states=..., settings_file=..., phase=..., blocker_families=...,
%   blocker_phases=..., whatif_bands_mhz=..., out_root=...) loads the phase
%   (load_ga_phase_inputs_rev1), finds the stuck radars with the mover
%   screen (exempt_infeasible_movers_rev1), and runs unblock_report_rev1
%   on them. Each lever is tested with every other stuck radar kept where
%   it is and every other mover still moving:
%
%     shortfall      MHz short at the best channel, and the radar that binds
%     blocker_moves  a blocker moves first, in an earlier step, within its
%                    family's band: blocker_families(k) moves into the band
%                    of blocker_phases(k) (<phase>_to_lo_mhz to
%                    <phase>_to_hi_mhz in the GA settings)
%     band           the stuck radar takes another band instead
%                    (whatif_bands_mhz, a cell of candidate vectors)
%
%   A phase with a <phase>_after setting needs prior_plan_file, the plan
%   CSV of that earlier phase.
%
%   Writes, in out_root/<run_id>/: unblock_<run_id>.csv (with blocker_type
%   and blocker_freq_mhz), exempt_<run_id>.csv, run_summary.txt.
%   lb_label is how the summary names the link budget.
%
%   Built-ins: readtable, ismember, unique.

arguments (Input)
    app
    opts.lb_file (1, 1) string
    opts.gmf_file (1, 1) string
    opts.states (1, :) string
    opts.states_tag (1, 1) string = ""   % name tag; "" for retune_states_tag_rev1(states)
    opts.settings_file (1, 1) string
    opts.phase (1, 1) string
    opts.blocker_families (:, 1) string
    opts.blocker_phases (:, 1) string
    opts.whatif_bands_mhz (:, 1) cell
    opts.out_root (1, 1) string
    opts.prior_plan_file (1, 1) string = ""
    opts.lb_label (1, 1) string = ""
end
arguments (Output)
    run_dir {mustBeText, mustBeNonempty, mustBeFolder}    % the run's folder
end

if numel(opts.blocker_families) ~= numel(opts.blocker_phases)
    error("retune:runInputs", "Give one phase per blocker family.");
end
if opts.lb_label == ""
    opts.lb_label = opts.lb_file;
end
states = opts.states;
states_tag = opts.states_tag;
if states_tag == ""
    states_tag = retune_states_tag_rev1(states);
end
phase = opts.phase;
gmf = read_fixed_header(opts.gmf_file);
gmf = gmf(ismember(string(gmf.state), states), :);
lb = read_fixed_header(opts.lb_file);
in_scope = ismember(string(lb.tx_gmf_serial), string(gmf.gmf_serial)) & ismember(string(lb.rx_gmf_serial), string(gmf.gmf_serial));
lb = lb(in_scope, :);
settings = read_ga_settings_rev1(app, opts.settings_file);
setting = @(name) str2double(settings.value(settings.setting == name));

override = table(strings(0, 1), zeros(0, 1), VariableNames=["gmf_serial", "freq_mhz"]);
after = settings.value(settings.setting == phase + "_after");
if ~isempty(after)
    if opts.prior_plan_file == ""
        error("retune:runInputs", "%s runs after %s; set prior_plan_file to that plan CSV.", phase, after);
    end
    p1 = read_fixed_header(opts.prior_plan_file);
    p1 = p1(p1.moved == 1, :);
    override = table(string(p1.radar_id), p1.new_freq_mhz, VariableNames=["gmf_serial", "freq_mhz"]);
end
[radars, edges] = load_ga_phase_inputs_rev1(app, gmf, lb, settings, phase, current_override=override);
[~, exempt] = exempt_infeasible_movers_rev1(app, radars, edges);
stuck = unique(exempt.radar_group);

% Where a blocker could move: its family's band.
raster = setting("raster_mhz");
fam = string(radars.family);
alt = cell(height(radars), 1);
band_text = strings(numel(opts.blocker_families), 1);
for k = 1:numel(opts.blocker_families)    % one band per family; built-ins considered: none
    lo = setting(opts.blocker_phases(k) + "_to_lo_mhz");
    hi = setting(opts.blocker_phases(k) + "_to_hi_mhz");
    if isempty(lo) || isempty(hi) || isnan(lo) || isnan(hi)
        error("retune:runInputs", "The GA settings have no band for phase %s.", opts.blocker_phases(k));
    end
    alt(fam == opts.blocker_families(k)) = {(lo:raster:hi)'};
    band_text(k) = opts.blocker_families(k) + " " + lo + "-" + hi + " MHz";
end

T = unblock_report_rev1(app, radars, edges, stuck, blocker_candidates_mhz=alt, bands_mhz=opts.whatif_bands_mhz);
[has, ib] = ismember(T.detail, string(radars.radar_id));
T.blocker_type = strings(height(T), 1);
T.blocker_freq_mhz = NaN(height(T), 1);
T.blocker_type(has) = string(radars.radar_type(ib(has)));
T.blocker_freq_mhz(has) = radars.current_freq_mhz(ib(has));

run_id = string(datetime("now", Format="yyyyMMdd_HHmm")) + "_" + phase + "_" + states_tag + "_unblock";
out_dir = fullfile(opts.out_root, run_id);
mkdir(out_dir);
writetable(exempt, fullfile(out_dir, "exempt_" + run_id + ".csv"));
writetable(T, fullfile(out_dir, "unblock_" + run_id + ".csv"));
free = T(T.frees & T.lever ~= "shortfall", :);
summary = [
    "run_id: " + run_id
    "phase: " + phase + "; states: " + strjoin(states, ", ") + "; link budget: " + opts.lb_label
    "stuck radars: " + numel(stuck) + " (" + height(exempt) + " records); report rows: " + height(T)
    "levers that free a radar: " + height(free)
    "blocker moves use the family band (" + strjoin(band_text, ", ") + ") and happen in an earlier step"
    "bands tried for the stuck radar (what-ifs): " + strjoin(cellfun(@(b) compose("%g-%g", min(b), max(b)), opts.whatif_bands_mhz), ", ")
    ];
writelines(summary, fullfile(out_dir, "run_summary.txt"));
disp(summary)
run_dir = string(out_dir);
end

function T = read_fixed_header(file)
opts = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve");
opts.VariableNamesLine = 1;
opts.DataLines = [2 Inf];
T = readtable(file, opts);
end
