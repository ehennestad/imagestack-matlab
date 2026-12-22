classdef MatlabArray < imagestack.data.abstract.ImageStackData
%MatlabArray ImageStackData implementation for in-memory matlab arrays.

    properties
        DataArray
    end

    methods
        function obj = MatlabArray(dataArray, options)
            arguments
                dataArray
                options.Description = ''
                options.DataDimensionArrangement char = ''
                options.StackDimensionArrangement char = ''
            end

            obj.DataArray = dataArray;
            obj.MetaData = imagestack.metadata.StackMetadata();
            obj.Description = options.Description;

            obj.assignDataSize()
            obj.assignDataType()

            if ~isempty(options.DataDimensionArrangement)
                obj.DataDimensionArrangement = options.DataDimensionArrangement;
            end
            obj.setDefaultDataDimensionArrangement()

            if ~isempty(options.StackDimensionArrangement)
                obj.StackDimensionArrangement = options.StackDimensionArrangement;
            end
            obj.setDefaultStackDimensionArrangement()

            obj.updateMetadata()
        end

        function insertImageData(obj, imageData, insertInd)
        %insertImageData Insert image data along the time dimension.
        %
        %   imageData is in data dimension order, must match the array in
        %   every dimension except T and must have the class of the array.
        %   insertInd is the timepoint that the first inserted image gets,
        %   from 1 to the number of timepoints plus 1. An array without a T
        %   dimension, such as a single image, becomes a time series with T
        %   as the last dimension.
            hasTimeDimension = contains(obj.DataDimensionArrangement, 'T');
            if hasTimeDimension
                timeDim = obj.getDataDimensionNumber('T');
            else
                timeDim = numel(obj.DataDimensionArrangement) + 1;
            end

            % Compare sizes over the same number of dimensions, so that
            % trailing singleton dimensions count as length 1.
            numDims = max(timeDim, numel(obj.DataDimensionArrangement));
            arraySize = size(obj.DataArray, 1:numDims);
            imageSize = size(imageData, 1:numDims);
            otherDims = setdiff(1:numDims, timeDim);

            if ~isequal(arraySize(otherDims), imageSize(otherDims)) ...
                    || ndims(imageData) > numDims
                error('IMAGESTACK:InsertSizeMismatch', ...
                    ['Image data of size %s cannot be inserted into data of size %s ', ...
                    '(%s). All dimensions except T must match.'], ...
                    mat2str(size(imageData)), mat2str(size(obj.DataArray)), ...
                    obj.DataDimensionArrangement)
            end

            % cat converts its inputs to one class. That can change the class
            % of the timepoints that the array already holds (uint16 into
            % double), or round and saturate the image (single into uint16).
            if ~strcmp(class(imageData), class(obj.DataArray))
                error("IMAGESTACK:InsertClassMismatch", ...
                    "Image data of class %s cannot be inserted into data of class %s. " + ...
                    "Convert the image data to %s with cast before inserting it.", ...
                    class(imageData), class(obj.DataArray), class(obj.DataArray))
            end

            numTimepoints = arraySize(timeDim);
            isValidIndex = isnumeric(insertInd) && isscalar(insertInd) ...
                && insertInd == round(insertInd) ...
                && insertInd >= 1 && insertInd <= numTimepoints + 1;
            if ~isValidIndex
                error('IMAGESTACK:InsertIndexOutOfRange', ...
                    'insertInd must be an integer from 1 to %d.', numTimepoints + 1)
            end

            % A colon range takes the class of an integer operand, which
            % cannot hold a timepoint count beyond that class.
            insertInd = double(insertInd);

            subsBefore = repmat({':'}, 1, numDims);
            subsBefore{timeDim} = 1:(insertInd-1);
            subsAfter = repmat({':'}, 1, numDims);
            subsAfter{timeDim} = insertInd:numTimepoints;

            obj.DataArray = cat(timeDim, obj.DataArray(subsBefore{:}), ...
                imageData, obj.DataArray(subsAfter{:}));

            % The arrangement gains its T before the size is assigned, so
            % that it describes every dimension of the new size.
            if ~hasTimeDimension
                obj.DataDimensionArrangement = [obj.DataDimensionArrangement, 'T'];
            end
            obj.assignDataSize()
            obj.updateMetadata()
        end

        function removeImageData(~, ~)
            error('IMAGESTACK:NotImplemented', ...
                'removeImageData is not implemented yet.')
        end
    end

    methods (Access = protected)
        function assignDataSize(obj)
            obj.DataSize = size(obj.DataArray);
        end

        function updateMetadata(obj)
        %updateMetadata Copy the current size, type and arrangement to MetaData.
            obj.MetaData.Size = obj.DataSize;
            obj.MetaData.Class = obj.DataType;
            obj.MetaData.DimensionArrangement = obj.DataDimensionArrangement;
            obj.MetaData.SizeX = obj.getDimLength('X');
            obj.MetaData.SizeY = obj.getDimLength('Y');
            obj.MetaData.SizeC = obj.getDimLength('C');
            obj.MetaData.SizeZ = obj.getDimLength('Z');
            obj.MetaData.SizeT = obj.getDimLength('T');
        end

        function assignDataType(obj)
            obj.DataType = class(obj.DataArray);
        end

        function data = getData(obj, subs)
            if all(cellfun(@(s) ischar(s) && isequal(s, ':'), subs))
                data = obj.DataArray;
            else
                data = obj.DataArray(subs{:});
            end
        end

        function setData(obj, subs, data)
            % Indexed assignment keeps the class and size of the array,
            % which DataType, DataSize and MetaData describe. This includes
            % an assignment where every subscript is a colon.
            obj.DataArray(subs{:}) = data;
        end

        function data = getLinearizedData(obj)
            % Elements are listed in stack dimension order, like size(obj).
            data = ipermute(obj.DataArray, obj.StackDimensionOrder);
            data = data(:);
        end
    end

    methods
        function varargout = max(obj, varargin)
            if nargout == 0
                max(obj.DataArray, varargin{:})
            else
                varargout = cell(1, nargout);
                [varargout{:}] = max(obj.DataArray, varargin{:});
            end
        end
    end
end
