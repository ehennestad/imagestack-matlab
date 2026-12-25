function filePath = stackFilePath(stack)
%stackFilePath Absolute path of the file of a stack, '' for an in-memory stack.
%
%   A stack read from several files gives the path of the first one.

    filePath = '';
    if stack.IsVirtual
        filePath = char(imagestack.processing.internal.absolutePath(stack.Data.FilePath));
    end
end
