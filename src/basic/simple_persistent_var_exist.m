function [var_exist]=simple_persistent_var_exist(app,file_name)
%simple_persistent_var_exist Check whether a file exists, and retry while the check fails.
%   Does the same as persisent_file_exist_app: waits 0.1 s after an error and
%   tries again, with no limit on the number of tries.
%
%   Inputs:
%     app        app handle or a double; not used
%     file_name  file name or path
%
%   Output:
%     var_exist  result of exist(file_name,'file'): 2 for a file, 7 for a
%                folder, 0 for none. exist also finds files on the MATLAB path.
%
%   See also persistent_delete_rev1, persistent_var_exist_with_corruption

arguments
    app %#ok<INUSA> not used; kept so that every helper is called the same way
    file_name {mustBeTextScalar, mustBeNonzeroLengthText}    % a bad name would retry forever
end

retry_exists=1;
while(retry_exists==1)
    try
        var_exist=exist(file_name,'file');
        retry_exists=0;
    catch
        retry_exists=1;
        pause(0.1)
    end
end
