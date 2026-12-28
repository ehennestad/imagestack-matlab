function replaceFile(temporaryPath, filePath)
%replaceFile Move a completely written file to its final path.
%
%   Both paths are in the same folder, so the move is a rename and filePath
%   never holds a part of a file. An existing file is replaced.

    [isMoved, message] = movefile(temporaryPath, filePath, 'f');
    if ~isMoved
        error('IMAGESTACK:ResultNotSaved', 'Could not write "%s": %s', filePath, message)
    end
end
