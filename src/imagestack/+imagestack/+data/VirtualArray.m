classdef (Abstract) VirtualArray < imagestack.data.abstract.ImageStackData
%VirtualArray Base class for file-backed imagestack data.

    properties (Abstract, Constant, Hidden)
        FILE_PERMISSION char
    end

    properties
        FilePath char = ''
        UseDynamicCache (1,1) logical = false
        % Number of images the cache holds. Assigning another value empties the cache.
        DynamicCacheSize (1,1) double {mustBePositive, mustBeInteger} = 1000
        IsTransient logical = false
    end

    properties (Access = protected)
        DynamicFrameCache imagestack.utility.FrameCache = imagestack.utility.FrameCache.empty
    end

    properties (Dependent)
        HasCachedData
    end

    methods (Abstract, Access = protected)
        getFileInfo(obj)
        createMemoryMap(obj)
    end

    methods (Abstract)
        data = readFrames(obj, frameIndex)
        writeFrames(obj, data, frameIndex)
    end

    methods
        function obj = VirtualArray(filePath, varargin)
            if isempty(filePath)
                return
            end

            [creationArgs, optionArgs] = obj.parseConstructorInputs(varargin{:});
            obj.applyOptions(optionArgs)

            if iscell(filePath)
                fileReference = filePath{1};
            else
                fileReference = filePath;
            end

            if ~isfile(fileReference) && ~isempty(creationArgs.DataSize)
                % createFile writes the data file and its metadata file,
                % so a size or a stack arrangement that does not fit the
                % data arrangement is rejected before the call.
                obj.DataSize = creationArgs.DataSize;
                obj.resolveDimensionArrangements()
                obj.createFile(fileReference, creationArgs.DataSize, ...
                    creationArgs.DataType)
            end

            obj.assignFilePath(filePath);
            obj.initializeMetaData()
            obj.getFileInfo()

            assert(~isempty(obj.DataSize), ...
                'DataSize should be set in getFileInfo or provided on creation.')
            assert(~isempty(obj.DataType), ...
                'DataType should be set in getFileInfo or provided on creation.')

            obj.restoreDataDimensionArrangement()
            obj.resolveDimensionArrangements()
            obj.createMemoryMap()
            obj.updateMetadata()

            if obj.UseDynamicCache
                obj.initializeDynamicFrameCache()
            end
        end

        function delete(obj)
            obj.writeMetadata()
            if obj.IsTransient && ~isempty(obj.FilePath) && isfile(obj.FilePath)
                obj.MetaData.deleteFile()
                delete(obj.FilePath)
            end
        end

        function set.UseDynamicCache(obj, newValue)
            oldValue = obj.UseDynamicCache;

            % An unchanged value keeps the cache and the images in it.
            if newValue ~= oldValue
                obj.UseDynamicCache = newValue;
                obj.updateDynamicFrameCache()
            end
        end

        function set.DynamicCacheSize(obj, newValue)
            oldValue = obj.DynamicCacheSize;

            if newValue ~= oldValue
                obj.DynamicCacheSize = newValue;

                % The cache of the new size starts empty, so the images
                % are read from the file again. When the new cache cannot
                % be created, the old cache stays, so the old size is
                % restored.
                try
                    obj.updateDynamicFrameCache()
                catch exception
                    obj.DynamicCacheSize = oldValue;
                    rethrow(exception)
                end
            end
        end

        function tf = get.HasCachedData(obj)
            tf = ~isempty(obj.DynamicFrameCache);
        end

        function setDynamicCacheEnabled(obj, tf)
        %setDynamicCacheEnabled Turn the frame cache on or off, like assigning UseDynamicCache.
            obj.UseDynamicCache = logical(tf);
        end

        function data = readData(obj, subs)
            if numel(subs) < numel(obj.DataSize)
                subs(end+1:numel(obj.DataSize)) = {1};
            end

            dim = obj.getFrameIndexingDimension();
            frameInd = obj.resolveFrameIndices(subs{dim});

            data = obj.readFrames(frameInd);
            subs{dim} = ':';
            data = data(subs{:});
        end

        function writeData(obj, subs, data)
            dim = obj.getFrameIndexingDimension();
            frameInd = obj.resolveFrameIndices(subs{dim});

            % writeFrames replaces whole frames. When the subscripts select
            % part of a frame, such as one channel, one plane or an image
            % region, the frames are read, the selected part is replaced,
            % and the frames are written back. All selected frames are in
            % memory at once, which is every frame when the frame
            % subscript is a colon.
            if ~obj.isWholeFrameSelection(subs, dim)
                frameData = obj.readFrames(frameInd);

                partSubs = subs;
                partSubs{dim} = ':';
                frameData(partSubs{:}) = data;
                data = frameData;
            end

            obj.validateFrameSize(data)
            obj.writeFrames(data, frameInd);

            if obj.HasCachedData
                obj.DynamicFrameCache.invalidateData(frameInd)
            end
        end

        function readMetadata(obj)
            obj.MetaData.readFromFile()
        end

        function writeMetadata(obj)
            % MetaData is empty when the constructor returned or failed
            % before creating it, and the destructor still runs for that
            % object.
            if strcmp(obj.FILE_PERMISSION, 'write') && ~obj.IsTransient ...
                    && ~isempty(obj.MetaData)
                obj.MetaData.writeToFile()
            end
        end
    end

    methods (Access = protected)
        function onDataSizeChanged(obj)
            onDataSizeChanged@imagestack.data.abstract.ImageStackData(obj)
            if obj.UseDynamicCache
                obj.initializeDynamicFrameCache()
            end
        end

        function onDataDimensionArrangementChanged(obj, oldValue, newValue)
            onDataDimensionArrangementChanged@imagestack.data.abstract.ImageStackData( ...
                obj, oldValue, newValue)

            % The cache is laid out along the frame dimension, which
            % depends on the arrangement.
            if obj.UseDynamicCache
                obj.initializeDynamicFrameCache()
            end
        end

        function tf = isWholeFrameSelection(obj, subs, frameDim)
        %isWholeFrameSelection True if subs select every element of every dimension except frameDim.
            tf = true;
            for i = setdiff(1:numel(subs), frameDim)
                dimLength = obj.getDimLength(obj.DataDimensionArrangement(i));
                isColon = ischar(subs{i}) && strcmp(subs{i}, ':');
                if ~isColon && ~isequal(reshape(subs{i}, 1, []), 1:dimLength)
                    tf = false;
                end
            end
        end

        function validateFrameSize(obj, data)
            dimX = obj.getDataDimensionNumber('X');
            dimY = obj.getDataDimensionNumber('Y');

            assert(size(data, dimX) == obj.DataSize(dimX), ...
                'Width of image data to write must match the image width.')
            assert(size(data, dimY) == obj.DataSize(dimY), ...
                'Height of image data to write must match the image height.')
        end

        function assignFilePath(obj, filePath)
            obj.FilePath = char(filePath);
        end

        function initializeMetaData(obj)
            if strcmp(obj.FILE_PERMISSION, 'write')
                obj.MetaData = imagestack.metadata.StackMetadata(obj.FilePath);
            else
                obj.MetaData = imagestack.metadata.StackMetadata();
            end
        end

        function updateMetadata(obj)
            if isempty(obj.MetaData.Size)
                obj.MetaData.Size = obj.DataSize;
            end
            if isempty(obj.MetaData.Class)
                obj.MetaData.Class = obj.DataType;
            end
            obj.MetaData.DimensionArrangement = obj.DataDimensionArrangement;
            obj.MetaData.SizeX = obj.getDimLength('X');
            obj.MetaData.SizeY = obj.getDimLength('Y');
            obj.MetaData.SizeC = obj.getDimLength('C');
            obj.MetaData.SizeZ = obj.getDimLength('Z');
            obj.MetaData.SizeT = obj.getDimLength('T');
            obj.writeMetadata()
        end

        function data = getData(obj, subs)
            if obj.HasCachedData
                data = obj.getDataUsingCache(subs);
            else
                data = obj.readData(subs);
            end
        end

        function setData(obj, subs, data)
            if ~strcmp(obj.FILE_PERMISSION, 'write')
                error('IMAGESTACK:ReadOnly', ...
                    'No write permission for %s.', class(obj))
            end
            obj.writeData(subs, data);
        end

        function data = getLinearizedData(~)
            error('IMAGESTACK:NotImplemented', ...
                ['Reading all elements with obj(:) is not supported for ', ...
                'virtual data. Use one subscript per dimension.'])
        end

        function subs = frameind2subs(obj, frameInd)
            numDims = max(3, ndims(obj));
            subs = repmat({':'}, 1, numDims);
            subs{obj.getFrameIndexingDimension()} = frameInd;
        end

        function frameIndices = resolveFrameIndices(obj, frameSubscript)
        %resolveFrameIndices Indices that a subscript selects along the frame dimension.
        %
        %   frameIndices = resolveFrameIndices(obj, frameSubscript) returns
        %   a row vector of indices. frameSubscript is ':', a logical mask
        %   or a numeric vector.
            if ischar(frameSubscript) && strcmp(frameSubscript, ':')
                frameDim = obj.getFrameIndexingDimension();
                frameIndices = 1:obj.getDimLength(obj.DataDimensionArrangement(frameDim));
            elseif islogical(frameSubscript)
                frameIndices = reshape(find(frameSubscript), 1, []);
            else
                frameIndices = reshape(frameSubscript, 1, []);
            end
        end
    end

    methods (Access = private)
        function [creationArgs, optionArgs] = parseConstructorInputs(~, varargin)
            creationArgs = struct('DataSize', [], 'DataType', '');
            optionArgs = struct('UseDynamicCache', false, ...
                'DynamicCacheSize', 1000, 'IsTransient', false, ...
                'DataDimensionArrangement', '', ...
                'StackDimensionArrangement', '');

            if numel(varargin) >= 2 && isnumeric(varargin{1}) ...
                    && (ischar(varargin{2}) || isstring(varargin{2}))
                creationArgs.DataSize = varargin{1};
                creationArgs.DataType = char(varargin{2});
                varargin = varargin(3:end);
            end

            if mod(numel(varargin), 2) ~= 0
                error('IMAGESTACK:InvalidInput', ...
                    'Name-value inputs must come in pairs.')
            end

            for i = 1:2:numel(varargin)
                optionArgs.(char(varargin{i})) = varargin{i+1};
            end
        end

        function applyOptions(obj, optionArgs)
            arrangementNames = {'DataDimensionArrangement', 'StackDimensionArrangement'};
            fieldNames = fieldnames(optionArgs);
            for i = 1:numel(fieldNames)
                fieldName = fieldNames{i};
                value = optionArgs.(fieldName);

                % An arrangement that was not passed is empty. Assigning it
                % would fail validation against the other arrangement.
                isOmittedArrangement = any(strcmp(fieldName, arrangementNames)) ...
                    && isempty(value);
                if isprop(obj, fieldName) && ~isOmittedArrangement
                    obj.(fieldName) = value;
                end
            end
        end

        function restoreDataDimensionArrangement(obj)
        %restoreDataDimensionArrangement Use the arrangement saved with the file.
        %
        %   An arrangement passed by the caller or assigned by the adapter
        %   takes precedence. Without either, the arrangement in MetaData
        %   is used, before setDefaultDataDimensionArrangement guesses one
        %   from the data size.
        %
        %   A saved arrangement that does not describe the data size raises
        %   an error with the path of the metadata file, because the caller
        %   did not pass that arrangement.
            savedArrangement = obj.MetaData.DimensionArrangement;
            if isempty(obj.DataDimensionArrangement) && ~isempty(savedArrangement)
                try
                    obj.assertArrangementDescribesSize(savedArrangement, obj.DataSize)
                catch exception
                    error(exception.identifier, ...
                        ['%s This arrangement was read from the metadata file ', ...
                        '"%s". Pass the correct DataDimensionArrangement once ', ...
                        'to replace it.'], exception.message, obj.MetaData.Filename)
                end
                obj.DataDimensionArrangement = savedArrangement;
            end
        end

        function resolveDimensionArrangements(obj)
        %resolveDimensionArrangements Fill in missing arrangements and compare both.
        %
        %   DataSize must be assigned, because the default data arrangement
        %   is guessed from it.
            obj.setDefaultDataDimensionArrangement()
            obj.setDefaultStackDimensionArrangement()
            obj.assertArrangementsMatch()
        end

        function assertArrangementsMatch(obj)
        %assertArrangementsMatch Require the same letters in both arrangements.
        %
        %   A StackDimensionArrangement from the caller is assigned before
        %   the data arrangement is known, so it is compared here, when
        %   both are resolved.
            if ~strcmp(sort(obj.DataDimensionArrangement), sort(obj.StackDimensionArrangement))
                error('IMAGESTACK:InvalidDimensionArrangement', ...
                    ['The stack arrangement "%s" is not a permutation of the ', ...
                    'data arrangement "%s". Pass a DataDimensionArrangement ', ...
                    'if the data is stored in another arrangement.'], ...
                    obj.StackDimensionArrangement, obj.DataDimensionArrangement)
            end
        end

        function updateDynamicFrameCache(obj)
        %updateDynamicFrameCache Create a new, empty frame cache or remove it.
        %
        %   UseDynamicCache decides which. The length of a new cache is
        %   DynamicCacheSize, or the length of the cached dimension of the
        %   data if that is smaller.
            if obj.UseDynamicCache
                obj.initializeDynamicFrameCache()
            else
                obj.DynamicFrameCache = imagestack.utility.FrameCache.empty;
            end
        end

        function initializeDynamicFrameCache(obj)
            % The size, type and arrangement are assigned one at a time
            % while the object is constructed.
            if isempty(obj.DataType) || isempty(obj.DataSize) ...
                    || isempty(obj.DataDimensionArrangement)
                return
            end
            obj.DynamicFrameCache = imagestack.utility.FrameCache(...
                obj.DataSize, obj.DataType, obj.DynamicCacheSize, ...
                'LeadingDimension', obj.getFrameIndexingDimension());
        end

        function data = getDataUsingCache(obj, subs)
            frameDim = obj.getFrameIndexingDimension();
            frameIndices = obj.resolveFrameIndices(subs{frameDim});

            % Fetch each frame once. The cache returns its hits in slot
            % order, so the requested order and any repeated indices are
            % restored from availableIndices below.
            [frameData, availableIndices, missIndices] = ...
                obj.DynamicFrameCache.fetchData(unique(frameIndices));

            if ~isempty(missIndices)
                readSubs = repmat({':'}, 1, ndims(obj));
                readSubs{frameDim} = missIndices;
                uncachedData = obj.readData(readSubs);
                obj.DynamicFrameCache.submitData(uncachedData, missIndices);

                frameData = cat(frameDim, frameData, uncachedData);
                availableIndices = [availableIndices, missIndices];
            end

            [~, positions] = ismember(frameIndices, availableIndices);
            subs{frameDim} = positions;
            data = frameData(subs{:});
        end
    end

    methods (Static)
        function createFile(~, ~, ~)
            error('IMAGESTACK:NotImplemented', ...
                'This virtual adapter cannot create new files.')
        end
    end
end
