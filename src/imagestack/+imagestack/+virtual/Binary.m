classdef Binary < imagestack.data.VirtualArray
%Binary VirtualArray adapter for raw binary stacks.

    properties (Constant, Hidden)
        FILE_PERMISSION = 'write'
        FILE_FORMATS = {'raw', 'bin', 'dat'}
    end

    properties (Access = private)
        MemMap
        IsDirty logical = false
    end

    methods
        function obj = Binary(filePath, varargin)
            obj@imagestack.data.VirtualArray(filePath, varargin{:})
        end

        function delete(obj)
            if obj.IsDirty
                obj.updateLastModified()
            end
            delete@imagestack.data.VirtualArray(obj)
        end

        function updateLastModified(obj)
        %updateLastModified Set the modification time of the file to now.
        %
        %   Writing through a memory map is not guaranteed to update the
        %   modification time, so file synchronization services can miss
        %   the change. The first element is rewritten with its own value.
        %   The file is opened with 'r+', because 'a+' appends every write
        %   to the end of the file.

            % The path of the memory map is absolute. FilePath can be
            % relative, and then names another file once the current folder
            % has changed.
            filePath = obj.MemMap.Filename;
            [fileId, errorMessage] = fopen(filePath, 'r+');
            if fileId == -1
                error('IMAGESTACK:FileNotOpened', ...
                    'Could not open "%s" to update its modification time: %s', ...
                    filePath, errorMessage)
            end
            cleanup = onCleanup(@() fclose(fileId));

            % The mapped file can have been replaced by another file with
            % the same path. The element is written only if the file holds
            % the mapped value, so that the data never changes.
            mappedElement = obj.MemMap.Data.ImageArray(1);
            storedElement = fread(fileId, 1, ['*', class(mappedElement)]);
            if isequaln(storedElement, mappedElement)
                frewind(fileId);
                fwrite(fileId, storedElement, class(storedElement));
            end
            obj.IsDirty = false;
        end
    end

    methods (Access = protected)
        function assignFilePath(obj, filePath)
            filePath = char(filePath);
            if isfolder(filePath)
                listing = dir(fullfile(filePath, '*.raw'));
                if isempty(listing)
                    error('IMAGESTACK:BinaryNotFound', ...
                        'Did not find a raw file in the specified folder.')
                end
                obj.FilePath = fullfile(filePath, listing(1).name);
                return
            end

            [~, ~, ext] = fileparts(filePath);
            if any(strcmpi(strrep(ext, '.', ''), obj.FILE_FORMATS))
                obj.FilePath = filePath;
            else
                error('IMAGESTACK:UnsupportedFileType', ...
                    'Binary adapter does not support "%s".', ext)
            end
        end

        function getFileInfo(obj)
            obj.readMetadata()
            obj.assignDataSize()
            obj.assignDataType()
        end

        function assignDataSize(obj)
            obj.DataSize = double(reshape(obj.MetaData.Size, 1, []));
        end

        function assignDataType(obj)
            obj.DataType = char(obj.MetaData.Class);
        end

        function createMemoryMap(obj)
            mapFormat = {obj.DataType, round(obj.DataSize), 'ImageArray'};
            obj.MemMap = memmapfile(obj.FilePath, 'Writable', true, ...
                'Format', mapFormat);
        end
    end

    methods
        function data = readFrames(obj, frameInd)
            subs = obj.frameind2subs(frameInd);
            data = obj.MemMap.Data.ImageArray(subs{:});
        end

        function writeFrames(obj, data, frameInd)
            subs = obj.frameind2subs(frameInd);
            obj.MemMap.Data.ImageArray(subs{:}) = data;
            obj.IsDirty = true;
        end
    end

    methods (Static)
        function createFile(filePath, arraySize, arrayClass)
            bytes = imagestack.data.abstract.ImageStackData.getImageDataByteSize(...
                arraySize, arrayClass);
            fileId = fopen(filePath, 'w');
            cleanup = onCleanup(@() fclose(fileId));
            if bytes > 0
                fwrite(fileId, 0, 'uint8', bytes-1);
            end

            % StackMetadata(filePath) reads a metadata file that exists at
            % this path, and such a file describes other data. Assigning the
            % path afterwards starts from the default values.
            metadata = imagestack.metadata.StackMetadata();
            metadata.assignFilepath(filePath)
            metadata.Size = arraySize;
            metadata.Class = arrayClass;
            metadata.writeToFile()
        end
    end
end
