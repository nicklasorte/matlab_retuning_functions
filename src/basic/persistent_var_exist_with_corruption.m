function [var_exist]=persistent_var_exist_with_corruption(app,file_name)
%persistent_var_exist_with_corruption Check that a MAT-file exists and loads; delete it if it is corrupt.
%   A server that stops during a save leaves a partial file. The function loads
%   the whole file to find that case, deletes the corrupt file, and returns 0 so
%   that the caller makes it again.
%
%   Inputs:
%     app        app handle or a double; not used
%     file_name  MAT-file name or path
%
%   Output:
%     var_exist  2 when the file exists and loads, 0 when it is missing or was
%                corrupt and deleted
%
%   Files:   deletes file_name when its load error or warning says that it is
%            corrupt or unreadable. A file that isn't a MAT-file counts as
%            unreadable, so don't pass one.
%   Limits:  retries every 0.1 s on any other load error, with no limit on the
%            number of tries.
%
%   See also simple_persistent_var_exist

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
        pause(1)
    end
end

%%%%%%%Try to load it and delete it if it is corrupted
if var_exist==2
    retry_check=1;
    tf_delete=0;
    while(retry_check==1)
        try
            warning('');
            load(file_name)
            retry_check=0;
            [warnMsg, warnId] = lastwarn;
            if ~isempty(warnMsg)
                %%%%%...react to warning...
                tf_find4=contains(warnMsg,'Unexpected end-of-file');
                if tf_find4==1
                    %%%%Delete File
                    delete(file_name)
                    retry_check=0;
                    tf_delete=1;
                end
            end
        catch error_msg
            temp_error_string=error_msg.message
            tf_find1=contains(temp_error_string,'File might be corrupt.')
            tf_find2=contains(temp_error_string,'Cannot read file')
            tf_find3=contains(temp_error_string,'Unable to read')
            file_name
            if tf_find1==1 || tf_find2==1 || tf_find3==1
                %%%%Delete File
                delete(file_name)
                retry_check=0;
                tf_delete=1;
            else
                retry_check=1;
                pause(0.1)
            end
        end
    end
    
    if tf_delete==1
        var_exist=0;
    end
end
end





