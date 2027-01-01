function [var_exist]=persisent_file_exist_app(app,file_name3)
%persisent_file_exist_app Check whether a file exists, and retry while the check fails.
%   A check on a shared folder can raise an error when the network drops. The
%   function waits 0.1 s and tries again until the check works, with no limit
%   on the number of tries.
%
%   Inputs:
%     app         app handle or a double; not used
%     file_name3  file name or path
%
%   Output:
%     var_exist  result of exist(file_name3,'file'): 2 for a file, 7 for a
%                folder, 0 for none. exist also finds files on the MATLAB path.
%
%   See also simple_persistent_var_exist, persistent_var_exist_with_corruption

arguments
    app %#ok<INUSA> not used; kept so that every helper is called the same way
    file_name3 {mustBeTextScalar, mustBeNonzeroLengthText}    % a bad name would retry forever
end

retry_exist=1;
while(retry_exist==1)
    try
        var_exist=exist(file_name3,'file');
        retry_exist=0;
    catch
        retry_exist=1;
        pause(0.1)
    end
end
end