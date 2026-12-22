function filePath = absolutePath(filePath)
%absolutePath Full path of a file or folder given relative to the current folder.
%
%   filePath = imagestack.utility.absolutePath(filePath) returns the path
%   as a character vector. An object that stores the full path addresses the
%   same file after the current folder changes.
%
%   Two kinds of paths are returned unchanged, because they do not depend on
%   the current folder: absolute paths, including paths that start with
%   "~/", and names that are not found in the current folder. imread looks up
%   the latter on the MATLAB search path.

    arguments
        filePath {mustBeTextScalar}
    end

    filePath = char(filePath);
    if isAbsolute(filePath)
        return
    end

    candidatePath = fullfile(pwd, filePath);
    if isfile(candidatePath) || isfolder(candidatePath)
        filePath = candidatePath;
    end
end

function tf = isAbsolute(filePath)
    if ispc
        absolutePattern = '^([A-Za-z]:|[\\/])';
    else
        absolutePattern = '^(/|~/)';
    end
    tf = ~isempty(regexp(filePath, absolutePattern, 'once'));
end
