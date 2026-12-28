function filePath = absolutePath(filePath)
%absolutePath Full path of a file or folder given relative to the current folder.
%
%   filePath = imagestack.utility.absolutePath(filePath) returns the path
%   as a character vector. An object that stores the full path addresses the
%   same file after the current folder changes.
%
%   Two kinds of paths are returned unchanged:
%   - Absolute paths, including paths that start with "~/".
%   - Relative paths that name no file or folder in the current folder, so
%     that imread can find the file on the MATLAB search path. Such a path
%     still depends on the current folder: after a change to a folder that
%     holds a file of that name, it names that file.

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
