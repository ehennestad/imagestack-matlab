function pathFolders = listPackagePathFolders()
%listPackagePathFolders List the folders that the installed toolbox adds to the path.
%
%   pathFolders = imagestacktools.listPackagePathFolders() returns the
%   absolute paths of src, its subfolders and the folder that defines the
%   modern variant of imagestack.data.abstract.ImageStackData.
%
%   An installed toolbox has the same path on every MATLAB release, so it
%   can hold one variant only. The modern variant needs R2021b, which is the
%   MinimumMatlabRelease in tools/MLToolboxInfo.json.
%
%   See also imagestack.internal.addIndexingVariantToPath

    sourceFolder = fullfile(imagestacktools.projectdir(), "src");
    pathFolders = string(strsplit(genpath(sourceFolder), pathsep));
    pathFolders(pathFolders == "") = [];

    % genpath skips folders named resources
    variantFolder = fullfile(sourceFolder, "imagestack", "resources", "indexing", "modern");
    pathFolders = [pathFolders, variantFolder];
end
