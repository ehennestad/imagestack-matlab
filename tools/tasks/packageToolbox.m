function [newVersion, mltbxPath] = packageToolbox(releaseType, versionString, varargin)
% packageToolbox - Package the ImageStack toolbox
%
%   The release workflow calls this function instead of
%   matbox.tasks.packageToolbox, which takes the same arguments after the
%   project folder and would leave the ImageStackData class off the path.

    arguments
        releaseType = "build"
        versionString = ""
    end
    arguments (Repeating)
        varargin
    end

    [newVersion, mltbxPath] = matbox.tasks.packageToolbox( ...
        imagestacktools.projectdir(), releaseType, versionString, ...
        varargin{:}, ...
        PathFolders=imagestacktools.listPackagePathFolders());
end
