classdef FolderResultStore < imagestack.processing.ResultStore
%FolderResultStore Save processing results as files in a folder.
%
%   store = imagestack.processing.FolderResultStore(folder) saves each
%   result as <folder>/<name>.mat, holding the variable "data", and each
%   text document as <folder>/<name>.json. The folder is created when the
%   first result is saved. Results of 2 GB or more are saved in the MAT-file
%   version 7.3, which supports them.
%
%   A file is first written under a temporary name in the folder and then
%   renamed, so a save that is interrupted leaves the previous file intact.
%
%   Example:
%       store = imagestack.processing.FolderResultStore("session1/processed");
%       store.saveData("Shifts", rand(100, 2))
%       shifts = store.loadData("Shifts");
%
%   See also imagestack.processing.MemoryResultStore

    properties (SetAccess = immutable)
        Folder (1,1) string     % Absolute path of the folder that holds the files
    end

    methods
        function obj = FolderResultStore(folder)
            arguments
                folder (1,1) string {mustBeNonzeroLengthText}
            end
            obj.Folder = imagestack.processing.internal.absolutePath(folder);
        end

        function saveData(obj, name, data)
            arguments
                obj
                name (1,1) string
                data
            end
            obj.assertValidName(name)
            obj.createFolder()

            TWO_GIGABYTES = 2^31;
            dataInfo = whos('data');
            if dataInfo.bytes < TWO_GIGABYTES
                fileVersion = '-v7';
            else
                fileVersion = '-v7.3';
            end

            temporaryPath = [tempname(char(obj.Folder)), '.mat'];
            cleanup = onCleanup(@() deleteIfPresent(temporaryPath));

            % save only warns when it leaves out a variable, for example
            % one that is too large for the file version.
            [previousMessage, previousIdentifier] = lastwarn('', '');
            restoreWarning = onCleanup(@() lastwarn(previousMessage, previousIdentifier));
            save(temporaryPath, 'data', fileVersion)
            saveWarning = lastwarn();
            if ~isempty(saveWarning)
                error('IMAGESTACK:ResultNotSaved', ...
                    'The result "%s" was not saved in "%s": %s', name, obj.Folder, saveWarning)
            end
            imagestack.processing.internal.replaceFile(temporaryPath, obj.getFilePath(name))
        end

        function data = loadData(obj, name)
            arguments
                obj
                name (1,1) string
            end
            obj.assertFileExists(name, ".mat")
            S = load(obj.getFilePath(name), 'data');
            data = S.data;
        end

        function tf = hasData(obj, name)
            arguments
                obj
                name (1,1) string
            end
            tf = isfile(obj.getFilePath(name));
        end

        function saveText(obj, name, text)
            arguments
                obj
                name (1,1) string
                text (1,1) string
            end
            obj.assertValidName(name)
            obj.createFolder()
            imagestack.processing.internal.writeTextFile(obj.getFilePath(name, ".json"), text)
        end

        function text = loadText(obj, name)
            arguments
                obj
                name (1,1) string
            end
            obj.assertFileExists(name, ".json")
            text = fileread(obj.getFilePath(name, ".json"));
        end

        function filePath = getFilePath(obj, name, extension)
        %getFilePath Path of the file of a result.
        %
        %   filePath = getFilePath(obj, name) is the path of the MAT file.
        %   filePath = getFilePath(obj, name, ".json") is the path of the
        %   text document.
            arguments
                obj
                name (1,1) string
                extension (1,1) string = ".mat"
            end
            filePath = fullfile(obj.Folder, name + extension);
        end
    end

    methods (Access = private)
        function createFolder(obj)
            if ~isfolder(obj.Folder)
                mkdir(obj.Folder)
            end
        end

        function assertFileExists(obj, name, extension)
            if ~isfile(obj.getFilePath(name, extension))
                error('IMAGESTACK:ResultNotFound', 'No result is saved under "%s" in "%s".', ...
                    name, obj.Folder)
            end
        end
    end
end

function deleteIfPresent(filePath)
    if isfile(filePath)
        delete(filePath)
    end
end
