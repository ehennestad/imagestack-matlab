classdef TiffMultiPart < imagestack.data.VirtualArray
%TiffMultiPart Generic TIFF stack adapter for single or multipart files.
%
%   filePath is a character vector or string scalar that names one file, or
%   a cell array or string array that lists the files of a multipart series
%   in the order to open them. When one file is named and all files with
%   its extension in its folder have names that differ only in digits, all
%   of those files are opened as one stack.
%
%   The pages of the file are read as timepoints (YXT, or YXCT for a color
%   file). Pass a DataDimensionArrangement to read them as planes (YXZ or
%   YXCZ) or, for a grayscale file, as channels (YXC).

    properties (Constant, Hidden)
        FILE_PERMISSION = 'read'
    end

    properties (Access = protected)
        FilePathList cell = {}
        FileInfo cell = {}
        FrameFileIndex double = []
        FrameInFileIndex double = []
    end

    methods
        function obj = TiffMultiPart(filePath, varargin)
            filePath = imagestack.virtual.TiffMultiPart.lookForMultipartFiles(filePath);
            obj@imagestack.data.VirtualArray(filePath, varargin{:})
        end
    end

    methods (Access = protected)
        function assignFilePath(obj, filePath)
            if iscell(filePath)
                obj.FilePathList = cellfun(@imagestack.utility.absolutePath, ...
                    filePath(:)', 'UniformOutput', false);
            else
                obj.FilePathList = {imagestack.utility.absolutePath(filePath)};
            end
            obj.FilePath = obj.FilePathList{1};
        end

        function getFileInfo(obj)
            obj.FileInfo = cell(size(obj.FilePathList));
            for i = 1:numel(obj.FilePathList)
                obj.FileInfo{i} = imfinfo(obj.FilePathList{i});
            end

            obj.assignDataSize()
            obj.assignDataType()
        end

        function createMemoryMap(~)
        end

        function assignDataSize(obj)
            numFramesPerFile = cellfun(@numel, obj.FileInfo);
            firstInfo = obj.FileInfo{1}(1);
            imageHeight = firstInfo.Height;
            imageWidth = firstInfo.Width;
            samplesPerPixel = getFieldOrDefault(firstInfo, 'SamplesPerPixel', 1);
            totalFrames = sum(numFramesPerFile);

            if samplesPerPixel > 1
                dataSize = [imageHeight, imageWidth, samplesPerPixel, totalFrames];
                supportedArrangements = {'YXCT', 'YXCZ'};
            else
                dataSize = [imageHeight, imageWidth, totalFrames];
                supportedArrangements = {'YXT', 'YXZ', 'YXC'};
            end

            if isempty(obj.DataDimensionArrangement)
                obj.DataDimensionArrangement = supportedArrangements{1};
            elseif ~any(strcmp(obj.DataDimensionArrangement, supportedArrangements))
                error('IMAGESTACK:InvalidDimensionArrangement', ...
                    ['The data arrangement "%s" does not describe this TIFF file. ', ...
                    'With %d sample(s) per pixel, the arrangement must be one of: %s.'], ...
                    obj.DataDimensionArrangement, samplesPerPixel, ...
                    strjoin(supportedArrangements, ', '))
            end
            obj.DataSize = dataSize;

            obj.FrameFileIndex = zeros(1, totalFrames);
            obj.FrameInFileIndex = zeros(1, totalFrames);

            insertAt = 1;
            for i = 1:numel(numFramesPerFile)
                current = insertAt:(insertAt + numFramesPerFile(i) - 1);
                obj.FrameFileIndex(current) = i;
                obj.FrameInFileIndex(current) = 1:numFramesPerFile(i);
                insertAt = current(end) + 1;
            end
        end

        function assignDataType(obj)
            obj.DataType = class(imread(obj.FilePathList{1}, 1));
        end
    end

    methods
        function data = readFrames(obj, frameInd)
            if isempty(frameInd)
                frameInd = [];
            end

            frameInd = reshape(frameInd, 1, []);
            sampleFrame = imread(obj.FilePathList{1}, 1);

            if ndims(sampleFrame) == 2
                data = zeros(size(sampleFrame, 1), size(sampleFrame, 2), ...
                    numel(frameInd), class(sampleFrame));
                for i = 1:numel(frameInd)
                    fileNum = obj.FrameFileIndex(frameInd(i));
                    frameInFile = obj.FrameInFileIndex(frameInd(i));
                    data(:, :, i) = imread(obj.FilePathList{fileNum}, frameInFile);
                end
            else
                data = zeros(size(sampleFrame, 1), size(sampleFrame, 2), ...
                    size(sampleFrame, 3), numel(frameInd), class(sampleFrame));
                for i = 1:numel(frameInd)
                    fileNum = obj.FrameFileIndex(frameInd(i));
                    frameInFile = obj.FrameInFileIndex(frameInd(i));
                    data(:, :, :, i) = imread(obj.FilePathList{fileNum}, frameInFile);
                end
            end
        end

        function writeFrames(~, ~, ~)
            error('IMAGESTACK:ReadOnly', ...
                'TiffMultiPart is read-only in the standalone toolbox.')
        end
    end

    methods (Static)
        function filepath = lookForMultipartFiles(filepath)
            % The bracket concatenation below needs character vectors.
            filepath = convertStringsToChars(filepath);
            if iscell(filepath) || isempty(filepath)
                return
            end

            [folder, ~, ext] = fileparts(filepath);
            listing = dir(fullfile(folder, ['*', ext]));
            listing = listing(~startsWith({listing.name}, '.'));

            if numel(listing) <= 1
                return
            end

            candidatePaths = fullfile({listing.folder}, {listing.name});
            stripped = regexprep(candidatePaths, '\d*', '');
            if numel(unique(stripped)) == 1
                filepath = candidatePaths;
            end
        end
    end
end

function value = getFieldOrDefault(S, fieldName, defaultValue)
if isfield(S, fieldName)
    value = S.(fieldName);
else
    value = defaultValue;
end
end
