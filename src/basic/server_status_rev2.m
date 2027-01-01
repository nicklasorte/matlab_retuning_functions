function server_status_rev2(app,tf_server_status)
%server_status_rev2 Tell the other servers that this server is running.
%   Saves <computer name>.mat in the shared status folder
%   Z:\MATLAB\Server_Status, then returns to the starting folder. Only the
%   compiled app writes the file; from source, it only shows messages.
%
%   Inputs:
%     app               app handle, or a double for no app
%     tf_server_status  1 to write the status file, 0 not to
%
%   Files:   writes Z:\MATLAB\Server_Status\<computer name>.mat
%   Limits:  Windows only: it needs the Z: drive and the COMPUTERNAME variable.
%            Every folder change and save retries with no limit on the number of
%            tries, so a missing Z: drive stops the run here.
%
%   See also disp_progress

arguments
    app    % app handle or a double; only passed on
    tf_server_status (1,1) {mustBeNumericOrLogical, mustBeMember(tf_server_status, [0 1])}
end

if tf_server_status==1
    if isdeployed==1  %%%%%%%%%Only doing this for the compiled app
        disp_progress(app,strcat('Updating Server Status: Line 25'))
        %tic;
        %%%%%%%%%%%%%%First check for the current directory. --> sim_folder
        sim_folder=cd

        %%%%%%%%%%%%%%%%%%Go to the server folder
        retry_cd=1;
        while(retry_cd==1)
            try
                cd('Z:\MATLAB\Server_Status')
                pause(0.1);
                retry_cd=0;
            catch
                retry_cd=1;
                pause(0.1)
                disp_progress(app,strcat('Error in Server Status: Line 40: Cant go to directory --> Z:\MATLAB\Server_Status'))
            end
        end


        %%%%%%%Get the computer name
        disp_progress(app,strcat('Updating Server Status: Line 46'))
        computer_name=getenv('COMPUTERNAME');

        %%%%%%%%%%%%%%Save the file name
        retry_save=1;
        while(retry_save==1)
            try
                save(strcat(computer_name,'.mat'),'computer_name')
                pause(0.1);
                retry_save=0;
            catch
                retry_save=1;
                pause(0.1)
                disp_progress(app,strcat('Error Server Status: Line 59: Cant save computer name'))
            end
        end

        %%%%%%%%%%Go back to the sim_folder
        retry_cd=1;
        while(retry_cd==1)
            try
                cd(sim_folder)
                pause(0.1);
                retry_cd=0;
            catch
                retry_cd=1;
                pause(0.1)
                disp_progress(app,strcat('Error Server Status: Line 73: Cant get back to the sim_folder -->',sim_folder))
            end
        end

        disp_progress(app,strcat('Successfully Updated Server Status'))
        %%%%%%%%%%%%Seems to be stopping after here.
        %toc;
    end
    disp_progress(app,strcat('Server Status:Line 81'))
end
disp_progress(app,strcat('Server Status:Line 83'))

end