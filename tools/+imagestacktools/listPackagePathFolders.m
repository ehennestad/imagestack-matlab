function pathFolders = listPackagePathFolders()
%listPackagePathFolders List the folders that the installed toolbox adds to the path.
%
%   pathFolders = imagestacktools.listPackagePathFolders() returns the
%   absolute paths of the folders that genpath returns for src, and of the
%   folder that defines the modern variant of
%   imagestack.data.abstract.ImageStackData. genpath leaves out namespace,
%   class, private and resources folders.
%
%   An installed toolbox has the same path on every MATLAB release, so it
%   can hold one variant only. The modern variant needs R2021b, so
%   MinimumMatlabRelease in tools/MLToolboxInfo.json must be R2021b or later.
%
%   See also imagestack.internal.addIndexingVariantToPath

    sourceFolder = fullfile(imagestacktools.projectdir(), "src");
    pathFolders = string(strsplit(genpath(sourceFolder), pathsep));
    pathFolders(pathFolders == "") = [];

    % genpath skips folders named resources
    variantFolder = fullfile(sourceFolder, "imagestack", "resources", "indexing", "modern");
    pathFolders = [pathFolders, variantFolder];
end
