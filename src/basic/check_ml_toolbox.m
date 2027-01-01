function [tf_ml_toolbox]=check_ml_toolbox(app)
%check_ml_toolbox Tell whether the Statistics and Machine Learning Toolbox is installed.
%   A compiled app returns 1 without looking, because the toolboxes that it
%   needs are packaged with it.
%
%   Input:
%     app  app handle, or [] for a run with no app; not used
%
%   Output:
%     tf_ml_toolbox  true when the toolbox is installed. "Installed" doesn't
%                    mean that a license is free.

arguments
    app = [] %#ok<INUSA> not used; kept so that every helper is called the same way
end

if isdeployed==1
    tf_ml_toolbox=1
else
    toolbox_pull = ver;
    tf_ml_toolbox=any(strcmp(cellstr(char(toolbox_pull.Name)), 'Statistics and Machine Learning Toolbox'));
end


end