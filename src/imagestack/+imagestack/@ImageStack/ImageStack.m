classdef ImageStack < handle
%ImageStack Front-end wrapper for stack-shaped image data.
%
%   ImageStack presents a user-facing view of stack data while delegating
%   storage and indexing details to an ImageStackData backend. The front
%   end is responsible for:
%   - current channel / plane selection
%   - standard versus extended indexing behavior
%   - chunk-oriented reads
%   - simple projection helpers

    properties
        Name char = 'UNNAMED'
        Data
        CurrentChannel {mustBeIndicesOrColon} = 1
        CurrentPlane {mustBeIndicesOrColon} = 1
        ChunkLength double = inf
        ColorModel char = 'Grayscale'
        CustomColorModel = []
    end

    properties (Dependent)
        MetaData
        DimensionOrder
        DataDimensionOrder
        DataType
        DynamicCacheEnabled
        IsVirtual
        HasStaticCache

        % Limits assigned by the user, or else the limits that
        % getDataIntensityLimits computed. Assign [] to compute them again.
        DataIntensityLimits
    end

    properties (Dependent, SetAccess = private)
        ImageHeight
        ImageWidth
        NumChannels
        NumPlanes
        NumTimepoints
        FrameSize
        NumFrames
        DataTypeIntensityLimits
    end

    properties (SetAccess = private, Hidden)
        % Number of times that Data was replaced or written through the
        % stack. An object that keeps a copy of the data compares it to
        % find out whether the copy is out of date. Changes made on the
        % backend handle itself are not counted (see set.Data).
        DataRevision (1,1) double = 0
    end

    properties (Access = private)
        ProjectionCache struct = struct()
        AssignedIntensityLimits = []
        ComputedIntensityLimits = []
        StaticCacheData = []
        StaticCacheFrameIndices = []
        StaticCacheDimensionOrder char = ''
    end

    methods
        function obj = ImageStack(dataReference, varargin)
            [stackOptions, dataOptions] = obj.parseConstructorInputs(varargin{:});

            obj.Data = obj.initializeData(dataReference, dataOptions{:});
            obj.Name = stackOptions.Name;
            obj.CurrentChannel = stackOptions.CurrentChannel;
            obj.CurrentPlane = stackOptions.CurrentPlane;
        end

        function set.Data(obj, newValue)
            if ~isa(newValue, 'imagestack.data.abstract.ImageStackData')
                error('IMAGESTACK:InvalidData', ...
                    ['Data must be an ImageStackData object, for example ', ...
                    'imagestack.data.MatlabArray. Got a value of class %s.'], ...
                    class(newValue))
            end
            obj.Data = newValue;

            % Projections, computed intensity limits and the static cache
            % describe the previous data. MATLAB assigns the backend back to this
            % property after a paren-indexed write such as
            % stack.Data(:, :, 1) = imageData, so those writes clear them
            % too. No other write does: a change made on the backend
            % handle itself (through a separate reference,
            % stack.Data.<property> = value, or a backend method) is not
            % seen here.
            obj.clearDerivedCaches()
        end

        function value = get.MetaData(obj)
            value = obj.Data.MetaData;
        end

        function value = get.DimensionOrder(obj)
            value = obj.Data.StackDimensionArrangement;
        end

        function value = get.DataDimensionOrder(obj)
            value = obj.Data.DataDimensionArrangement;
        end

        function value = get.DataType(obj)
            value = obj.Data.DataType;
        end

        function value = get.DynamicCacheEnabled(obj)
            if obj.isVirtualBackend()
                value = obj.Data.UseDynamicCache;
            else
                value = false;
            end
        end

        function value = get.IsVirtual(obj)
            value = obj.isVirtualBackend();
        end

        function value = get.HasStaticCache(obj)
            % The dimension order can change through the backend handle,
            % which does not run set.Data. Data cached in another order
            % would be read along the wrong axes, so it does not count.
            value = ~isempty(obj.StaticCacheData) ...
                && strcmp(obj.StaticCacheDimensionOrder, obj.DimensionOrder);
        end

        function value = get.DataIntensityLimits(obj)
            if ~isempty(obj.AssignedIntensityLimits)
                value = obj.AssignedIntensityLimits;
            else
                value = obj.ComputedIntensityLimits;
            end
        end

        function set.DataIntensityLimits(obj, newValue)
            obj.AssignedIntensityLimits = newValue;
            obj.ComputedIntensityLimits = [];
        end

        function set.DynamicCacheEnabled(obj, newValue)
            tf = obj.normalizeSwitchValue(newValue);

            if ~obj.isVirtualBackend()
                if tf
                    error('IMAGESTACK:DynamicCacheUnavailable', ...
                        'Dynamic cache is only available for virtual backends.')
                end
                return
            end

            obj.Data.setDynamicCacheEnabled(tf)
        end

        function value = get.ImageHeight(obj)
            value = obj.getDimensionLength('Y');
        end

        function value = get.ImageWidth(obj)
            value = obj.getDimensionLength('X');
        end

        function value = get.NumChannels(obj)
            value = obj.getDimensionLength('C');
        end

        function value = get.NumPlanes(obj)
            value = obj.getDimensionLength('Z');
        end

        function value = get.NumTimepoints(obj)
            value = obj.getDimensionLength('T');
        end

        function value = get.FrameSize(obj)
            value = [obj.ImageHeight, obj.ImageWidth];
        end

        function value = get.NumFrames(obj)
            % Kept for NANSEN compatibility: selected channels times
            % selected planes times timepoints. Prefer NumChannels,
            % NumPlanes and NumTimepoints, which are defined per axis.
            value = obj.getSelectionLength(obj.CurrentChannel, 'C') * ...
                obj.getSelectionLength(obj.CurrentPlane, 'Z') * ...
                obj.NumTimepoints;
        end

        function value = get.DataTypeIntensityLimits(obj)
            value = imagestack.data.abstract.ImageStackData.getImageIntensityLimits( ...
                obj.DataType);
        end

        function varargout = size(obj, varargin)
            [varargout{1:nargout}] = size(obj.Data, varargin{:});
        end

        function value = ndims(obj)
            value = ndims(obj.Data);
        end

        function data = getFrameSet(obj, frameInd, mode)
        %getFrameSet Read stack data through the current front-end view.
        %
        %   frameInd selects timepoints. A stack without a T dimension is
        %   indexed along planes instead, and a stack without T and Z
        %   along channels.
        %
        %   `standard` mode respects CurrentChannel and CurrentPlane.
        %   `extended` mode returns all channels and planes.
        %   Along the axis that frameInd indexes, frameInd is the selection
        %   in both modes: in a YXZ stack, frameInd replaces CurrentPlane
        %   in standard mode, and extended mode returns the planes in
        %   frameInd.
        %   Both modes return data in stack dimension order.
        %
        %   frameInd can also be 'all' or ':', or 'cache' to read the frames
        %   stored with addToStaticCache. mode, CurrentChannel and
        %   CurrentPlane apply to the cached frames as they do to the stack.
        %   'cache' reads all frames when nothing is cached, and for
        %   in-memory data, where every frame is already in memory. Other
        %   text raises IMAGESTACK:InvalidFrameIndex.
            if nargin < 2 || isempty(frameInd)
                frameInd = ':';
            end
            if nargin < 3 || isempty(mode)
                mode = 'standard';
            end

            [frameInd, useStaticCache] = obj.resolveFrameIndKeyword(frameInd);

            subs = obj.buildAccessSubs(frameInd, mode);

            if ~useStaticCache
                data = obj.Data(subs{:});
            else
                data = obj.StaticCacheData(subs{:});
            end
        end

        function writeFrameSet(obj, imageArray, frameInd)
        %writeFrameSet Write stack data through the current front-end view.
        %
        %   frameInd selects indices of the same axis as in getFrameSet. It
        %   can also be 'all' or ':', which is the default.
            if nargin < 3 || isempty(frameInd)
                frameInd = ':';
            end

            frameInd = resolveFrameIndText(frameInd, "all");

            subs = obj.buildAccessSubs(frameInd, 'standard');

            obj.validateWriteFrameSetInput(imageArray, subs)
            obj.Data(subs{:}) = imageArray;
        end

        function data = getChunk(obj, chunkIndex, chunkLength, dim)
        %getChunk Data of chunk number chunkIndex along a dimension.
        %
        %   dim is 'C', 'Z' or 'T'. It defaults to the axis that getFrameSet
        %   indexes.
            if nargin < 3 || isempty(chunkLength)
                chunkLength = obj.ChunkLength;
            end
            if nargin < 4 || isempty(dim)
                dim = obj.getDefaultChunkDimension();
            end

            dim = upper(char(dim));
            [frameIndices, ~] = obj.getChunkedFrameIndices(chunkLength, ...
                chunkIndex, dim);

            % Index the requested axis directly. getFrameSet always indexes
            % the access axis, which differs from dim when chunking along C,
            % or along Z in a stack that also has T. A stack without the
            % requested axis is a single chunk.
            subs = obj.buildIndexingSubs('extended');
            axisNumber = obj.getStackAxisNumber(dim);
            if ~isempty(axisNumber)
                subs{axisNumber} = frameIndices;
            end
            data = obj.Data(subs{:});
        end

        function projectionImage = getProjection(obj, projectionName, frameInd, dim, mode)
            if nargin < 3 || isempty(frameInd)
                frameInd = 'all';
            end
            if nargin < 4 || isempty(dim)
                dim = obj.getAccessAxisName();
                if isempty(dim)
                    % A single image has no access axis. The first dimension
                    % after the stack dimensions has length 1, and max, min
                    % and mean along it return the image.
                    dim = numel(obj.DimensionOrder) + 1;
                end
            end
            if nargin < 5 || isempty(mode)
                mode = 'standard';
            end

            if strcmp(mode, 'extended')
                tmpStack = obj.getFrameSet(frameInd, 'extended');
            else
                tmpStack = obj.getFrameSet(frameInd, 'standard');
            end
            if ischar(dim) || isstring(dim)
                dimName = upper(char(dim));
                dim = obj.getStackAxisNumber(dimName);
                if isempty(dim)
                    error('IMAGESTACK:UnknownDimension', ...
                        'Cannot project along dimension "%s". The stack dimensions are %s.', ...
                        dimName, obj.DimensionOrder)
                end
            end

            switch lower(projectionName)
                case {'avg', 'mean', 'average'}
                    projectionImage = mean(tmpStack, dim);
                    projectionImage = cast(projectionImage, obj.DataType);
                case {'max', 'maximum'}
                    projectionImage = max(tmpStack, [], dim);
                case {'min', 'minimum'}
                    projectionImage = min(tmpStack, [], dim);
                case {'std', 'standard_deviation'}
                    projectionImage = std(single(tmpStack), 0, dim);
                    projectionImage = cast(projectionImage, 'single');
                otherwise
                    error('IMAGESTACK:UnsupportedProjection', ...
                        'Unsupported projection "%s".', projectionName)
            end

        end

        function dataSize = getFrameSetSize(obj, frameInd, mode)
        %getFrameSetSize Return the size of a requested frame set.
        %
        %   The size is that of the array getFrameSet returns for the same
        %   inputs, including the keywords 'all' and 'cache'.
            if nargin < 2 || isempty(frameInd)
                frameInd = ':';
            end
            if nargin < 3 || isempty(mode)
                mode = 'standard';
            end

            [frameInd, useStaticCache] = obj.resolveFrameIndKeyword(frameInd);

            subs = obj.buildAccessSubs(frameInd, mode);

            if ~useStaticCache
                % size(obj.Data) reports a dimension of length 0 as 1, so the
                % lengths are looked up per dimension.
                stackSize = arrayfun(@(letter) obj.getDimensionLength(letter), obj.DimensionOrder);
                dataSize = obj.getIndexedDataSize(stackSize, subs);
            else
                cacheSize = size(obj.StaticCacheData, 1:numel(subs));
                dataSize = obj.getIndexedDataSize(cacheSize, subs);
            end
        end

        function projectionImage = getFullProjection(obj, projectionName)
        %getFullProjection Return a cached projection for the current view.
            cacheKey = obj.getProjectionCacheKey(projectionName);
            if isfield(obj.ProjectionCache, cacheKey)
                projectionImage = obj.ProjectionCache.(cacheKey);
                return
            end

            projectionImage = obj.getProjection(projectionName, 'all', [], 'standard');
            obj.ProjectionCache.(cacheKey) = projectionImage;
        end

        function frameIndices = getMovingWindowFrameIndices(obj, frameNum, windowLength, dim)
        %getMovingWindowFrameIndices Indices of a moving window around frameNum.
        %
        %   frameIndices = getMovingWindowFrameIndices(obj, frameNum, windowLength)
        %   returns windowLength consecutive indices that include frameNum,
        %   along the axis that getFrameSet indexes: timepoints, or planes
        %   in a stack without T, or channels in a stack without T and Z.
        %   windowLength is a positive integer. An axis shorter than
        %   windowLength returns all its indices.
        %
        %   An odd window is centered on frameNum. An even window cannot be
        %   centered, so it takes the extra index before frameNum, as
        %   movmean, movsum and movmedian do: windowLength 4 at frameNum 10
        %   gives 8:11. Near either end of the stack the window is shifted
        %   inward, not shortened: windowLength 5 at frameNum 1 gives 1:5.
        %
        %   frameIndices = getMovingWindowFrameIndices(obj, frameNum, windowLength, dim)
        %   takes the window along dim, which is 'C', 'Z' or 'T'.
            arguments
                obj
                frameNum (1,1) double
                windowLength (1,1) double {mustBeInteger, mustBePositive}
                dim = []
            end

            if isempty(dim)
                dim = obj.getDefaultChunkDimension();
            end

            dim = upper(char(dim));
            obj.validateChunkDimension(dim)
            numFrames = obj.getDimensionLength(dim);

            numIndices = min(windowLength, numFrames);
            numBefore = floor(numIndices/2);
            firstIndex = frameNum - numBefore;
            firstIndex = min(max(firstIndex, 1), numFrames-numIndices+1);
            frameIndices = firstIndex:(firstIndex+numIndices-1);
        end

        function dimNumber = getDimensionNumber(obj, dimName)
            dimNumber = obj.getStackAxisNumber(upper(char(dimName)));
        end

        function limits = getDataIntensityLimits(obj)
            if ~isempty(obj.DataIntensityLimits)
                limits = obj.DataIntensityLimits;
                return
            end

            if isprop(obj.MetaData, 'DataIntensityLimits') ...
                    && ~isempty(obj.MetaData.DataIntensityLimits)
                limits = obj.MetaData.DataIntensityLimits;
            else
                data = obj.getFullImage();
                limits = double([min(data(:)), max(data(:))]);
                if any(~isfinite(limits)) || isempty(limits)
                    limits = double(obj.DataTypeIntensityLimits);
                end
            end

            obj.ComputedIntensityLimits = limits;
        end

        function sampleRate = getSampleRate(obj)
            sampleRate = obj.MetaData.SampleRate;
        end

        function data = getFullImage(obj)
            data = obj.getFrameSet('all', 'extended');
        end

        function addToStaticCache(obj, imData, frameIndices)
        %addToStaticCache Store image data for getFrameSet(obj, 'cache').
        %
        %   The cache holds one array and a new call replaces it. It is
        %   cleared when Data is replaced or written to through the stack:
        %   by writeFrameSet, insertImage or stack.Data(...) = value. An
        %   empty imData also clears it. The cache is not used while the
        %   stack has another dimension order than when it was stored.
        %
        %   imData is in stack dimension order and holds every channel and
        %   plane, as getFrameSet(obj, frameIndices, 'extended') returns it.
        %
        %   frameIndices is stored with imData. No method reads it.
            if nargin < 3
                frameIndices = [];
            end

            if ~isempty(imData)
                obj.assertCacheCoversFrames(imData)
            end

            obj.StaticCacheData = imData;
            obj.StaticCacheFrameIndices = frameIndices;
            obj.StaticCacheDimensionOrder = obj.DimensionOrder;
            obj.clearProjectionCache()
        end

        function byteSize = getCacheByteSize(obj)
            byteSize = 0;

            if ~isempty(obj.StaticCacheData)
                byteSize = byteSize + imagestack.data.abstract.ImageStackData.getImageDataByteSize( ...
                    size(obj.StaticCacheData), class(obj.StaticCacheData));
            end

            if obj.IsVirtual && obj.Data.UseDynamicCache
                bytesPerFrame = imagestack.data.abstract.ImageStackData.getImageDataByteSize( ...
                    obj.FrameSize, obj.DataType);
                byteSize = byteSize + bytesPerFrame * obj.Data.DynamicCacheSize;
            end
        end

        function insertImage(obj, imageData, insertInd)
        %insertImage Insert image data as new timepoints of an in-memory stack.
        %
        %   imageData must match the stack in every dimension except T and
        %   must have the class of the stack data (DataType). It can hold
        %   several timepoints, which are inserted as one block. insertInd
        %   is the timepoint the first inserted image gets and defaults to
        %   the end of the stack. A stack without a T dimension, such as a
        %   single image, becomes a time series.
        %
        %   Raises IMAGESTACK:InsertNotSupported for a file-backed stack, a
        %   stack with more than one plane, and a stack whose data
        %   dimension order differs from its stack dimension order.
            if nargin < 3 || isempty(insertInd)
                insertInd = obj.NumTimepoints + 1;
            end

            if obj.IsVirtual
                error('IMAGESTACK:InsertNotSupported', ...
                    'insertImage is only implemented for in-memory stacks.')
            end

            if obj.NumPlanes > 1
                error('IMAGESTACK:InsertNotSupported', ...
                    'insertImage does not yet support multi-plane stacks.')
            end

            % imageData arrives in stack dimension order and the backend
            % stores data dimension order. They must agree, otherwise the
            % image would need permuting before it is inserted.
            if ~strcmp(obj.DataDimensionOrder, obj.DimensionOrder)
                error('IMAGESTACK:InsertNotSupported', ...
                    ['insertImage does not yet support a backend whose data ', ...
                    'dimension order (%s) differs from the stack order (%s).'], ...
                    obj.DataDimensionOrder, obj.DimensionOrder)
            end

            obj.Data.insertImageData(imageData, insertInd)
            obj.clearDerivedCaches()
        end

        function downsampledStack = downsampleT(obj, n, method)
            if nargin < 3 || isempty(method)
                method = 'mean';
            end

            if ~contains(obj.DimensionOrder, 'T')
                error('IMAGESTACK:NoTimeDimension', ...
                    ['downsampleT combines timepoints, and the stack has no ', ...
                    'time dimension. The stack dimensions are %s.'], ...
                    obj.DimensionOrder)
            end

            if n < 1 || mod(n, 1) ~= 0
                error('IMAGESTACK:InvalidDownsampleFactor', ...
                    'Downsample factor must be a positive integer.')
            end

            numOutputFrames = floor(obj.NumTimepoints / n);
            if numOutputFrames < 1
                error('IMAGESTACK:InvalidDownsampleFactor', ...
                    'Downsample factor exceeds the number of timepoints.')
            end

            frameDim = obj.getAccessAxisNumber();
            reducedFrames = cell(1, numOutputFrames);
            for i = 1:numOutputFrames
                frameIndices = (i-1) * n + (1:n);
                frameBlock = obj.getFrameSet(frameIndices, 'standard');
                reducedFrames{i} = obj.reduceFrameBlock(frameBlock, frameDim, method);
            end

            reducedData = cat(frameDim, reducedFrames{:});
            downsampledStack = imagestack.ImageStack(reducedData, ...
                'DataDimensionArrangement', obj.DimensionOrder);
        end

        function chunkLength = chooseChunkLength(obj, dataType, pctMemoryLoad, dim)
        %chooseChunkLength Find a conservative chunk length for processing.
        %
        %   dim is 'C', 'Z' or 'T'. It defaults to the axis that getFrameSet
        %   indexes.
            if nargin < 2 || isempty(dataType)
                dataType = obj.DataType;
            end
            if nargin < 3 || isempty(pctMemoryLoad)
                pctMemoryLoad = 1/8;
            end
            if nargin < 4 || isempty(dim)
                dim = obj.getDefaultChunkDimension();
            end

            dim = upper(char(dim));
            obj.validateChunkDimension(dim)

            availableMemoryBytes = obj.getAvailableMemoryBytes();
            availableMemoryBytes = max(1, floor(availableMemoryBytes * pctMemoryLoad));

            bytesPerFrame = imagestack.data.abstract.ImageStackData.getImageDataByteSize( ...
                [obj.ImageHeight, obj.ImageWidth], dataType);
            chunkLength = floor(availableMemoryBytes / bytesPerFrame);
            chunkLength = max(1, chunkLength);

            switch dim
                case 'T'
                    chunkLength = floor(chunkLength / max(1, obj.NumChannels * obj.NumPlanes));
                case 'Z'
                    chunkLength = floor(chunkLength / max(1, obj.NumChannels * obj.NumTimepoints));
                case 'C'
                    chunkLength = floor(chunkLength / max(1, obj.NumPlanes * obj.NumTimepoints));
            end

            chunkLength = max(1, chunkLength);
            chunkLength = min(chunkLength, obj.getDimensionLength(dim));
        end

        function chunkSize = getChunkSize(obj, chunkSizeBytes, dim)
        %getChunkSize Array size of a chunk of chunkSizeBytes along a dimension.
        %
        %   dim is 'C', 'Z' or 'T'. It defaults to the axis that getFrameSet
        %   indexes.
            if nargin < 3 || isempty(dim)
                dim = obj.getDefaultChunkDimension();
            end
            dim = upper(char(dim));
            obj.validateChunkDimension(dim)

            frameSize = [obj.ImageHeight, obj.ImageWidth];
            bytesPerFrame = imagestack.data.abstract.ImageStackData.getImageDataByteSize( ...
                frameSize, obj.DataType);
            n = floor(chunkSizeBytes / bytesPerFrame);

            switch dim
                case 'T'
                    n = max(1, floor(n / max(1, obj.NumChannels * obj.NumPlanes)));
                case 'Z'
                    n = max(1, floor(n / max(1, obj.NumChannels * obj.NumTimepoints)));
                case 'C'
                    n = max(1, floor(n / max(1, obj.NumPlanes * obj.NumTimepoints)));
            end

            % size(obj.Data) is in stack order, so the axis number must be
            % too. A stack without the requested axis is a single chunk.
            chunkSize = size(obj.Data);
            axisNumber = obj.getStackAxisNumber(dim);
            if ~isempty(axisNumber)
                chunkSize(axisNumber) = min(chunkSize(axisNumber), n);
            end
        end

        function [indices, numChunks] = getChunkedFrameIndices(obj, numFramesPerChunk, chunkIndex, dim, firstIdx, lastIdx)
        %getChunkedFrameIndices Split the indices of a dimension into chunks.
        %
        %   dim is 'C', 'Z' or 'T'. It defaults to the axis that getFrameSet
        %   indexes, so indices can be passed to getFrameSet when dim is
        %   not given.
            if nargin < 2 || isempty(numFramesPerChunk) || isequal(numFramesPerChunk, inf)
                numFramesPerChunk = obj.ChunkLength;
            end
            if nargin < 3 || isempty(chunkIndex)
                chunkIndex = [];
            end
            if nargin < 4 || isempty(dim)
                dim = obj.getDefaultChunkDimension();
            end
            if nargin < 5 || isempty(firstIdx)
                firstIdx = 1;
            end
            if nargin < 6 || isempty(lastIdx)
                lastIdx = inf;
            end

            dim = upper(char(dim));
            obj.validateChunkDimension(dim)

            dimLength = obj.getDimensionLength(dim);
            lastIdx = min(dimLength, lastIdx);
            if firstIdx > lastIdx
                error('IMAGESTACK:InvalidInterval', ...
                    'firstIdx must be less than or equal to lastIdx.')
            end

            numSlices = (lastIdx - firstIdx) + 1;
            numFramesPerChunk = min(numFramesPerChunk, numSlices);
            if isempty(numFramesPerChunk) || numFramesPerChunk < 1
                error('IMAGESTACK:InvalidChunkLength', ...
                    'Chunk length must be a positive integer.')
            end

            firstFrames = firstIdx:numFramesPerChunk:lastIdx;
            lastFrames = firstFrames + numFramesPerChunk - 1;
            lastFrames(end) = lastIdx;

            numChunks = numel(firstFrames);
            indices = arrayfun(@(i) firstFrames(i):lastFrames(i), ...
                1:numChunks, 'UniformOutput', false);

            if isempty(chunkIndex)
                return
            end

            if isscalar(chunkIndex)
                indices = indices{chunkIndex};
            else
                indices = indices(chunkIndex);
            end
        end
    end

    methods (Access = private)
        function [stackOptions, dataOptions] = parseConstructorInputs(~, varargin)
            stackOptions = struct('Name', 'UNNAMED', ...
                'CurrentChannel', 1, 'CurrentPlane', 1);
            dataOptions = {};

            if isempty(varargin)
                return
            end

            if mod(numel(varargin), 2) ~= 0
                error('IMAGESTACK:InvalidInput', ...
                    'Name-value inputs must come in pairs.')
            end

            for i = 1:2:numel(varargin)
                name = varargin{i};
                value = varargin{i+1};
                switch string(name)
                    case "Name"
                        stackOptions.Name = value;
                    case "CurrentChannel"
                        stackOptions.CurrentChannel = value;
                    case "CurrentPlane"
                        stackOptions.CurrentPlane = value;
                    otherwise
                        dataOptions(end+1:end+2) = {name, value}; %#ok<AGROW>
                end
            end
        end

        function dimLength = getDimensionLength(obj, dimName)
            % DataSize has no entry for a trailing dimension of length 1,
            % and it keeps a length of 0, which size(obj.Data) reports as 1.
            dataAxis = strfind(obj.Data.DataDimensionArrangement, dimName);
            if isempty(dataAxis) || dataAxis > numel(obj.Data.DataSize)
                dimLength = 1;
            else
                dimLength = obj.Data.DataSize(dataAxis);
            end
        end

        function axisNumber = getStackAxisNumber(obj, dimName)
        %getStackAxisNumber Resolve a dimension letter to its stack axis.
        %
        %   obj.Data is indexed in stack dimension order in both standard
        %   and extended mode, so every axis number used by the front end
        %   is resolved against DimensionOrder. Returns [] when the stack
        %   has no such dimension.
            axisNumber = strfind(obj.DimensionOrder, dimName);
        end

        function axisName = getAccessAxisName(obj)
        %getAccessAxisName Letter of the axis that frameInd indexes.
        %
        %   getFrameSet, writeFrameSet and getFrameSetSize index timepoints
        %   (T) when present, otherwise planes (Z), otherwise channels (C).
        %   Returns '' for a single image, which has no such axis.
            axisName = '';
            for candidate = 'TZC'
                if contains(obj.DimensionOrder, candidate)
                    axisName = candidate;
                    return
                end
            end
        end

        function dim = getDefaultChunkDimension(obj)
        %getDefaultChunkDimension Dimension of the chunk methods when dim is not given.
        %
        %   This is the axis that frameInd indexes, so the indices of a
        %   chunk can be passed to getFrameSet. A single image has no such
        %   axis and counts as one timepoint.
            dim = obj.getAccessAxisName();
            if isempty(dim)
                dim = 'T';
            end
        end

        function axisNumber = getAccessAxisNumber(obj)
        %getAccessAxisNumber Stack axis number of the access axis, [] if none.
            axisNumber = obj.getStackAxisNumber(obj.getAccessAxisName());
        end

        function subs = buildIndexingSubs(obj, mode)
        %buildIndexingSubs Build front-end subscripts for a read request.
            if nargin < 2 || isempty(mode)
                mode = 'standard';
            end

            subs = repmat({':'}, 1, numel(obj.DimensionOrder));

            if strcmp(mode, 'extended')
                return
            end

            dimC = obj.getStackAxisNumber('C');
            if ~isempty(dimC)
                subs{dimC} = obj.selectionToSubscript(obj.CurrentChannel);
            end

            dimZ = obj.getStackAxisNumber('Z');
            if ~isempty(dimZ)
                subs{dimZ} = obj.selectionToSubscript(obj.CurrentPlane);
            end
        end

        function subscript = selectionToSubscript(~, selection)
        %selectionToSubscript Convert a channel or plane selection to a subscript.
        %
        %   A selection is a vector of indices or a colon. Indexing needs
        %   the colon as a character, so a string ":" is converted.
            subscript = selection;
            if isstring(selection)
                subscript = char(selection);
            end
        end

        function [frameInd, useStaticCache] = resolveFrameIndKeyword(obj, frameInd)
        %resolveFrameIndKeyword Replace the keywords 'all' and 'cache' by ':'.
        %
        %   Text that is neither a keyword nor a colon raises an error.
        %
        %   useStaticCache is true when frameInd is 'cache' and a virtual
        %   stack has a static cache. In-memory data is read in full, since
        %   the cache would only hide frames that are already in memory.
            isCacheRequested = strcmp(frameInd, 'cache');
            frameInd = resolveFrameIndText(frameInd, ["all", "cache"]);
            useStaticCache = isCacheRequested && obj.IsVirtual && obj.HasStaticCache;
        end

        function assertCacheCoversFrames(obj, imData)
        %assertCacheCoversFrames Require cached data to hold complete frames.
        %
        %   CurrentChannel and CurrentPlane can change after the data is
        %   cached, so the cache needs every channel and plane. Only the
        %   axis that frameInd indexes can be shorter than in the stack.
            numDims = numel(obj.DimensionOrder);
            cacheSize = size(imData, 1:max(numDims, ndims(imData)));
            expectedSize = size(obj.Data, 1:numel(cacheSize));

            accessAxis = obj.getAccessAxisNumber();
            expectedSize(accessAxis) = cacheSize(accessAxis);

            if ~isequal(cacheSize, expectedSize)
                error('IMAGESTACK:InvalidCacheSize', ...
                    ['Data of size %s cannot be cached for a %s stack of size %s. ', ...
                    'It must hold every channel and plane, as getFrameSet ', ...
                    'returns in extended mode.'], mat2str(size(imData)), ...
                    obj.DimensionOrder, mat2str(size(obj.Data)))
            end
        end

        function subs = buildAccessSubs(obj, frameInd, mode)
        %buildAccessSubs Subscripts selecting frameInd along the access axis.
            subs = obj.buildIndexingSubs(mode);
            accessAxis = obj.getAccessAxisNumber();

            if ~isempty(accessAxis)
                subs{accessAxis} = frameInd;
            else
                % A single image has no access axis, so its only index is 1.
                isWholeImage = (ischar(frameInd) && strcmp(frameInd, ':')) ...
                    || isequal(frameInd, 1);
                if ~isWholeImage
                    error('IMAGESTACK:FrameIndexOutOfRange', ...
                        'The stack is a single image, so the only valid frame index is 1.')
                end
            end
        end

        function validateWriteFrameSetInput(obj, imageArray, subs)
            expectedSize = size(obj.Data);
            for i = 1:numel(subs)
                if ~(ischar(subs{i}) || isstring(subs{i}))
                    expectedSize(i) = countSelectedIndices(subs{i});
                end
            end

            imageSize = size(imageArray);
            maxLen = max(numel(expectedSize), numel(imageSize));
            expectedSize(end+1:maxLen) = 1;
            imageSize(end+1:maxLen) = 1;

            assert(isequal(expectedSize, imageSize), ...
                'IMAGESTACK:InvalidWriteSize', ...
                'Input data size does not match the requested frame selection.')

            if obj.isVirtualBackend() && ~strcmp(obj.Data.DataType, class(imageArray))
                error('IMAGESTACK:InvalidWriteType', ...
                    'Input data type (%s) must match backend data type (%s).', ...
                    class(imageArray), obj.Data.DataType)
            end
        end

        function tf = isVirtualBackend(obj)
            tf = isa(obj.Data, 'imagestack.data.VirtualArray');
        end

        function tf = normalizeSwitchValue(~, value)
            if isstring(value) || ischar(value)
                switch lower(char(value))
                    case 'on'
                        tf = true;
                    case 'off'
                        tf = false;
                    otherwise
                        error('IMAGESTACK:InvalidSwitchValue', ...
                            'DynamicCacheEnabled must be set to on/off or logical.')
                end
            else
                tf = logical(value);
            end
        end

        function count = getSelectionLength(obj, selection, dimName)
            if ischar(selection) || isstring(selection)
                if strcmp(selection, ':')
                    count = obj.getDimensionLength(dimName);
                    return
                end
            end

            count = max(1, numel(selection));
        end

        function validateChunkDimension(~, dim)
            assert(any(strcmp(dim, {'C', 'Z', 'T'})), ...
                'IMAGESTACK:InvalidChunkDimension', ...
                'dim must be ''C'', ''Z'', or ''T''')
        end

        function availableMemoryBytes = getAvailableMemoryBytes(~)
            availableMemoryBytes = [];

            try
                memoryStats = memory;
                if isstruct(memoryStats) && isfield(memoryStats, 'MemAvailableAllArrays')
                    availableMemoryBytes = double(memoryStats.MemAvailableAllArrays);
                end
            catch
            end

            if isempty(availableMemoryBytes) || ~isfinite(availableMemoryBytes) || availableMemoryBytes <= 0
                availableMemoryBytes = 512 * 1024^2;
            end
        end

        function dataSize = getIndexedDataSize(~, baseSize, subs)
            dataSize = zeros(1, numel(subs));
            for i = 1:numel(subs)
                if ischar(subs{i}) || isstring(subs{i})
                    dataSize(i) = baseSize(i);
                else
                    dataSize(i) = countSelectedIndices(subs{i});
                end
            end

            while numel(dataSize) > 2 && dataSize(end) == 1
                dataSize(end) = [];
            end
        end

        function cacheKey = getProjectionCacheKey(obj, projectionName)
            channelKey = regexprep(mat2str(obj.CurrentChannel), '[^0-9A-Za-z]', '_');
            planeKey = regexprep(mat2str(obj.CurrentPlane), '[^0-9A-Za-z]', '_');
            projectionKey = regexprep(lower(char(projectionName)), '[^0-9A-Za-z]', '_');
            % The dimension order can change through the backend handle,
            % which does not run set.Data and so does not clear the cache.
            cacheKey = sprintf('%s_c%s_z%s_%s', projectionKey, channelKey, ...
                planeKey, obj.DimensionOrder);
        end

        function clearDerivedCaches(obj)
        %clearDerivedCaches Drop everything computed or copied from Data.
        %
        %   Intensity limits assigned by the user are a setting and are kept.
        %   DataRevision is increased, which tells an object that keeps a copy
        %   of the data that the copy is out of date.
            obj.clearProjectionCache()
            obj.ComputedIntensityLimits = [];
            obj.StaticCacheData = [];
            obj.StaticCacheFrameIndices = [];
            obj.DataRevision = obj.DataRevision + 1;
        end

        function clearProjectionCache(obj)
            obj.ProjectionCache = struct();
        end

        function reducedBlock = reduceFrameBlock(obj, frameBlock, dim, method)
            switch lower(method)
                case {'mean', 'avg', 'average'}
                    reducedBlock = mean(frameBlock, dim);
                    reducedBlock = cast(reducedBlock, obj.DataType);
                case {'max', 'maximum'}
                    reducedBlock = max(frameBlock, [], dim);
                case {'min', 'minimum'}
                    reducedBlock = min(frameBlock, [], dim);
                otherwise
                    error('IMAGESTACK:UnsupportedDownsampleMethod', ...
                        'Unsupported downsample method "%s".', method)
            end
        end
    end
end

function numIndices = countSelectedIndices(subscript)
%countSelectedIndices Number of indices that a numeric subscript or logical mask selects.
    if islogical(subscript)
        numIndices = nnz(subscript);
    else
        numIndices = numel(subscript);
    end
end

function mustBeIndicesOrColon(selection)
%mustBeIndicesOrColon Validate a channel or plane selection.
%
%   Text other than a colon is rejected, because indexing uses character
%   codes: '3' would select index 51.
    isText = ischar(selection) || isstring(selection);
    if isText && ~isequal(string(selection), ":")
        error('IMAGESTACK:InvalidSelection', ...
            'The selection must be numeric indices or '':''. Got the text "%s".', ...
            strjoin(string(selection), ", "))
    end
end

function frameInd = resolveFrameIndText(frameInd, keywords)
%resolveFrameIndText Replace a colon or one of the keywords by ':'.
%
%   Numeric and logical indices are returned unchanged. Other text is
%   rejected, because indexing uses character codes: '3' would select
%   index 51.
    if ~(ischar(frameInd) || isstring(frameInd))
        return
    end

    indexText = string(frameInd);
    acceptedText = [":", keywords];
    if ~(isscalar(indexText) && ismember(indexText, acceptedText))
        error('IMAGESTACK:InvalidFrameIndex', ...
            'The frame index must be numeric or logical, or one of: %s. Got the text "%s".', ...
            strjoin("'" + acceptedText + "'", ", "), strjoin(indexText, ", "))
    end
    frameInd = ':';
end
