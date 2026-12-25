function filePath = absolutePath(filePath)
%absolutePath Absolute path of a file or folder that may not exist yet.
%
%   filePath = absolutePath(filePath) resolves a relative path against the
%   current folder, "~" against the home folder, and "." and ".." folders
%   where the parent folder exists. filePath is a string scalar.

    arguments
        filePath (1,1) string
    end

    if ispc
        isAbsolute = ~isempty(regexp(filePath, '^([A-Za-z]:[\\/]|\\\\)', 'once'));
    else
        if filePath == "~" || startsWith(filePath, "~/")
            filePath = getenv("HOME") + extractAfter(filePath, 1);
        end
        isAbsolute = startsWith(filePath, "/");
    end
    if ~isAbsolute
        filePath = fullfile(string(pwd), filePath);
    end

    % dir lists "." first, with the resolved path of the folder.
    if isfolder(filePath)
        listing = dir(filePath);
        filePath = string(listing(1).folder);
    else
        [folder, name, extension] = fileparts(filePath);
        if isfolder(folder)
            listing = dir(folder);
            filePath = fullfile(string(listing(1).folder), name + extension);
        end
    end
end
