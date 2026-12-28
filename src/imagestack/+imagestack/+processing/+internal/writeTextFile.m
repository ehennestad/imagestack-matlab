function writeTextFile(filePath, text)
%writeTextFile Write text to a UTF-8 file and replace an existing file.
%
%   The text is written to a temporary file in the same folder first, so
%   an interrupted call leaves the previous file intact.

    arguments
        filePath (1,1) string
        text (1,1) string
    end

    temporaryPath = tempname(char(fileparts(filePath)));
    [fileId, message] = fopen(temporaryPath, 'w', 'n', 'UTF-8');
    if fileId == -1
        error('IMAGESTACK:ResultNotSaved', 'Could not write "%s": %s', filePath, message)
    end
    fprintf(fileId, '%s', text);
    fclose(fileId);
    imagestack.processing.internal.replaceFile(temporaryPath, filePath)
end
