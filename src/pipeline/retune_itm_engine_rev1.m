function e = retune_itm_engine_rev1(app, tf_itm_dll, seadlib_dir)
%retune_itm_engine_rev1  Pick and check the ITM engine for path loss (tf_itm_dll).
%
%   e = retune_itm_engine_rev1(app, tf_itm_dll, seadlib_dir) returns the
%   path loss engine for the run (Nick, December 15, 2026: a tf_itm_dll
%   flag for the pipeline):
%     false  matlab_itm (ITM v1.4 in MATLAB, its own terrain tiles, takeoff
%            angles from the terrain profile); runs anywhere
%     true   SEADLib's ITM DLL (ITMAcs.ITMP2P) with the USGS terrain in
%            seadlib_dir (C:\USGS), as ITMP2P_mechanism_rev4_embed_height
%            uses it, and smooth-earth takeoff angles
%            (itm_seadlib_compute_rev1); Windows only
%   With true, the run stops here unless it's on Windows and seadlib_dir
%   holds SEADLib.dll (the compiled app looks for the packaged DLL), so a
%   wrong setup fails before step 1 rather than during path loss.
%
%   e fields: name ("matlab_itm" or "seadlib_dll"), tf_itm_dll, seadlib_dir.
%
%   Errors: retune:seadlib.
%
%   Built-ins: ispc, isfile, isfolder, which.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    tf_itm_dll (1, 1) logical
    seadlib_dir (1, 1) string
end

e = struct(name="matlab_itm", tf_itm_dll=false, seadlib_dir=seadlib_dir);
if ~tf_itm_dll
    return
end
if ~ispc
    error("retune:seadlib", "tf_itm_dll is true, but the SEADLib ITM DLL runs only on Windows; this is %s.", computer);
end
if ~isfolder(seadlib_dir)
    error("retune:seadlib", "tf_itm_dll is true, but the USGS terrain folder isn't there: %s", seadlib_dir);
end
if isdeployed
    dll = string(which("SEADLib.dll"));
else
    dll = fullfile(seadlib_dir, "SEADLib.dll");
end
if dll == "" || ~isfile(dll)
    error("retune:seadlib", "tf_itm_dll is true, but SEADLib.dll isn't in %s.", seadlib_dir);
end
e = struct(name="seadlib_dll", tf_itm_dll=true, seadlib_dir=seadlib_dir);
end
