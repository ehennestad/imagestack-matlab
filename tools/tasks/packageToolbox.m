function [newVersion, mltbxPath] = packageToolbox(varargin)
% packageToolbox - Package the ImageStack toolbox
%
%   The release workflow calls this function instead of
%   matbox.tasks.packageToolbox, which takes the same arguments after the
%   project folder and would leave the ImageStackData class off the path.

    [newVersion, mltbxPath] = matbox.tasks.packageToolbox( ...
        imagestacktools.projectdir(), ...
        varargin{:}, ...
        PathFolders=imagestacktools.listPackagePathFolders());
end
