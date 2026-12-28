classdef ImageStackDataCore < handle
%ImageStackDataCore Shared backend logic for stack-shaped image data.
%
%   Subclasses own the source data and implement storage-specific reads
%   and writes. This base class owns shared dimension semantics, including:
%   - source data arrangement
%   - stack-facing arrangement
%   - stack size derived from the current arrangement mapping
%
%   ABSTRACT METHODS
%       assignDataSize(obj)
%       assignDataType(obj)
%       getData(obj, subs)
%       setData(obj, data, subs)
%       data = getLinearizedData(obj)

% - - - - - - - - - - - - PROPERTIES - - - - - - - - - - - - - - - - - - -

    properties (Constant, Hidden) % Default values and names for dimensions
        DEFAULT_DIMENSION_ARRANGEMENT = 'YXCZT'
        DIMENSION_NAMES = {'Height', 'Width', 'Channel', 'Plane', 'Time'}
    end

    properties
        Description = '';
    end
       
    properties (SetAccess = protected) % Size and type of original data
        MetaData imagestack.metadata.StackMetadata
        DataSize                        % Length of each dimension of the original data array
        DataType                        % Data type for the original data array
        BitDepth
    end
    
    properties % Specification of data dimension arrangement
        DataDimensionArrangement char   % Letter sequence describing the arrangement of dimensions in the data (input layer), i.e 'YXCT'
        StackDimensionArrangement char  % Letter sequence describing the arrangement of dimensions in the stack (output layer)
    end

    properties (SetAccess = private)
        % Length of each dimension according to the stack-centric dimension
        % ordering. The size of a scalar object applies until the data size
        % and both dimension arrangements are set: functions such as isprop
        % read size(obj), and isprop returns false in R2021a for an object
        % of empty size.
        StackSize = [1, 1]
    end
    
    properties (GetAccess = protected, SetAccess = private)
        StackDimensionOrder             % Numeric vector describing the order of dimensions in the stack
    end
    
% - - - - - - - - - - - - - METHODS - - - - - - - - - - - - - - - - - - -

    methods (Abstract, Access = protected) % ABSTRACT METHODS
        
        assignDataSize(obj)
        
        assignDataType(obj)
        
        getData(obj, subs)
        
        setData(obj, data, subs)
        
        data = getLinearizedData(obj)
        
    end
    
    methods
    
        function varargout = size(obj, dim)
        %SIZE Implement size function to mimic array functionality.
            
            numObj = builtin('numel', obj);
            if numObj > 1
                varargout = {numObj}; return
            end

            stackSize = obj.StackSize;

            % Dimensions beyond the stack dimensions have length 1.
            if nargin == 2
                stackSize(end+1:max(dim)) = 1;
            end
            
            % Return length of each dimension in a row vector
            if nargin == 1 && (nargout == 1 || ~nargout)
                varargout{1} = stackSize;
            
            % Return length of specified dimension, dim
            elseif nargin == 2 && (nargout == 1 || ~nargout)
                
                varargout{1} = stackSize(dim);
                
            % Make sure the number of dimensions requested matches the
            % number of outputs requested
            elseif nargin >= 2 && nargout > 1
                msg = 'Incorrect number of output arguments. Number of output arguments must equal the number of input dimension arguments.';
                assert(numel(dim) == nargout, msg)
                
                varargout = cell(1, nargout);
                for i = 1:numel(dim)
                    varargout{i} = stackSize(dim(i));
                end
                    
            % Return length of each dimension separately
            elseif nargin == 1 && nargout > 1
                varargout = cell(1, nargout);
                for i = 1:nargout
                    if i <= numel(stackSize)
                        varargout{i} = stackSize(i);
                    else
                        varargout{i} = 1;
                    end
                end
            end
        end
        
        function ndim = ndims(obj)
        %NDIMS Implement ndims function to mimic array functionality.
            
            %ndim = numel(obj.DataSize);
            % Use dataDimensionArrangement instead because trailing
            % singleton dimensions are automatically removed, and in some
            % cases the stack will have a singleton dimension as the
            % last dimension:
            ndim = numel(obj.DataDimensionArrangement);
        end
        
        function name = getDataAdapterClass(obj)
            fullClassName = class(obj);
            splitClassName = strsplit(fullClassName, '.');
            name = splitClassName{end};
        end
    end
    
    methods % Set methods for properties
        
        function set.DataSize(obj, newValue)
            obj.assertArrangementDescribesSize( ...
                obj.DataDimensionArrangement, newValue) %#ok<MCSUP>
            obj.DataSize = newValue;
            obj.onDataSizeChanged()
        end
        
        function set.DataDimensionArrangement(obj, newValue)
            obj.validateDimensionArrangement(newValue)
            obj.assertArrangementDescribesSize(newValue, obj.DataSize) %#ok<MCSUP>
            oldValue = obj.DataDimensionArrangement;
            
            if ~strcmp(newValue, oldValue)
                obj.DataDimensionArrangement = newValue;
                obj.onDataDimensionArrangementChanged(oldValue, newValue)
            end
        end
        
        function set.StackDimensionArrangement(obj, newValue)
            refValue = obj.DataDimensionArrangement; %#ok<MCSUP>
            obj.validateDimensionArrangement(newValue, refValue)
            
            obj.StackDimensionArrangement = newValue;
            obj.rebuildDerivedDimensionState()
        end
        
        function set.StackDimensionOrder(obj, newValue)
            obj.StackDimensionOrder = newValue;
        end
    end
    
    methods
        function enablePreprocessing(~)
            % Subclasses may override
        end
        function disablePreprocessing(~)
            % Subclasses may override
        end
    end
    
    methods (Access = protected) % Internal updating (change to private?) onDataSizeChanged must be protected...
        
        function varargout = referenceStackData(obj, stackSubs)
            % A colon subscript is the character ':'. The number 58 has the
            % same character code and is a linear index.
            isColon = isscalar(stackSubs) && ischar(stackSubs{1}) ...
                && strcmp(stackSubs{1}, ':');
            if isColon
                varargout{1} = obj.getLinearizedData();
                return
            end

            numRequestedDim = numel(stackSubs);

            if numRequestedDim == ndims(obj)
                dataSubs = obj.rearrangeSubs(stackSubs);
            elseif numRequestedDim == 1
                % A linear index counts elements in stack dimension order,
                % like size(obj). It is converted to one subscript per
                % dimension. Backends read rectangular blocks, so a list
                % of scattered elements cannot be gathered.
                linearIndex = stackSubs{1};
                if ~(isnumeric(linearIndex) && isscalar(linearIndex))
                    error('IMAGESTACK:LinearIndexingNotSupported', ...
                        ['Indexing with one subscript supports a single linear ', ...
                        'index. Use one subscript per dimension (%d) to read ', ...
                        'several elements.'], ndims(obj))
                end
                stackSize = size(obj);
                numElements = prod(stackSize);
                if linearIndex < 1 || linearIndex > numElements
                    error('IMAGESTACK:LinearIndexOutOfRange', ...
                        ['Linear index %d is out of range. It must be between 1 ', ...
                        'and the number of elements (%d).'], ...
                        linearIndex, numElements)
                end
                [elementSubs{1:ndims(obj)}] = ind2sub(stackSize, linearIndex);
                dataSubs = obj.rearrangeSubs(elementSubs);
            else
                error('IMAGESTACK:InvalidIndexing', ...
                    'Requested number of dimensions does not match number of data dimensions.')
            end

            data = obj.getData(dataSubs);
            varargout{1} = ipermute(data, obj.StackDimensionOrder);
        end

        function assignStackData(obj, stackSubs, data)
            if numel(stackSubs) ~= ndims(obj)
                error('IMAGESTACK:InvalidIndexing', ...
                    'Indexing does not match stack size.')
            end
            obj.assertSubsWithinSize(stackSubs)

            dataSubs = obj.rearrangeSubs(stackSubs);
            data = permute(data, obj.StackDimensionOrder);
            obj.setData(dataSubs, data)
        end

        function assertSubsWithinSize(obj, stackSubs)
        %assertSubsWithinSize Require that an assignment addresses existing elements.
        %
        %   MATLAB enlarges an array that is assigned to outside its size.
        %   DataSize would keep the old size, and the added elements could
        %   not be read.
            for i = 1:numel(stackSubs)
                subscript = stackSubs{i};
                if ischar(subscript) && strcmp(subscript, ':')
                    continue
                elseif islogical(subscript)
                    lastIndex = find(subscript, 1, 'last');
                else
                    lastIndex = max(double(subscript(:)));
                end

                dimensionName = obj.StackDimensionArrangement(i);
                dimLength = obj.getDimLength(dimensionName);
                if lastIndex > dimLength
                    error('IMAGESTACK:AssignmentOutOfRange', ...
                        ['The index in position %d is %d and must not exceed %d, ', ...
                        'the length of dimension %s. Assigning data does not ', ...
                        'enlarge a stack. Use insertImage to add timepoints to ', ...
                        'an in-memory stack.'], i, lastIndex, dimLength, dimensionName)
                end
            end
        end

        function varargout = forwardReference(~, value, indexOp)
            [varargout{1:nargout}] = value.(indexOp);
        end

        function n = getForwardedListLength(~, value, indexOp, indexContext)
            n = listLength(value, indexOp, indexContext);
        end

        function setDefaultDataDimensionArrangement(obj)
        %setDefaultDataDimensionArrangement Assign default property value
        %
        %   Set data dimension arrangement based on default assumptions.
        
            % Return if data dimension arrangement is already set
            if ~isempty(obj.DataDimensionArrangement)
                return
            end
            
            % Count dimensions
            nDim = numel(obj.DataSize);

            % Single image frame
            if nDim == 2
                defaultDimensionArrangement = 'YX';

            % Assume a 3D array with 3 frames is a multichannel (RGB) image
            elseif nDim == 3 && obj.DataSize(3) == 3
                defaultDimensionArrangement = 'YXC';

            % Assume a 3D array with N frames is a timeseries stack
            elseif nDim == 3 && obj.DataSize(3) ~= 3
                defaultDimensionArrangement = 'YXT';

            % Assume a 4D array is a multichannel timeseries stack
            elseif nDim == 4
                defaultDimensionArrangement = 'YXCT';

            % Assume a 5D array is a multichannel volumetric timeseries stack
            elseif nDim == 5
                defaultDimensionArrangement = 'YXCZT';

            else
                error('IMAGESTACK:TooManyDimensions', ...
                    ['Data of size %s has %d dimensions. A stack can have at ', ...
                    'most %d, one for each of the letters "%s".'], ...
                    mat2str(obj.DataSize), nDim, ...
                    numel(obj.DEFAULT_DIMENSION_ARRANGEMENT), ...
                    obj.DEFAULT_DIMENSION_ARRANGEMENT)
            end

            % Set the property value
            obj.DataDimensionArrangement = defaultDimensionArrangement;

        end
        
        function setDefaultStackDimensionArrangement(obj)
                
            % Return if stack/output dimension arrangement is already set
            if ~isempty(obj.StackDimensionArrangement)
                return
            end
            
            if isempty(obj.DataDimensionArrangement)
                return
            end

            obj.StackDimensionArrangement = ...
                obj.getCanonicalStackArrangement(obj.DataDimensionArrangement);
            
        end
        
        function onDataDimensionArrangementChanged(obj, oldValue, newValue)
            obj.normalizeDimensionInputs()

            if ~isempty(obj.MetaData)
                obj.MetaData.DimensionArrangement = obj.DataDimensionArrangement;
            end

            if ~isempty(oldValue) && ~isempty(obj.StackDimensionArrangement)
                obj.StackDimensionArrangement = ...
                    obj.reconcileStackArrangement(oldValue, newValue);
            else
                obj.rebuildDerivedDimensionState()
            end
        end
        
        function rebuildStackDimensionOrder(obj)
        %rebuildStackDimensionOrder Recompute the data-to-stack permutation.
        
            [Lia, Locb] = ismember(obj.DataDimensionArrangement, ...
                obj.StackDimensionArrangement);
            
            obj.StackDimensionOrder = Locb(Lia);
        end
        
        function dim = getDataDimensionNumber(obj, dimensionName)
            dim = strfind(obj.DataDimensionArrangement, dimensionName);
        end
        
        function dimLength = getDimLength(obj, dimensionName)
        %getDimLength Get length of dimension given by letter
        %
        %   dimLength = getDimLength(obj, dimensionName) where
        %   dimensionName is 'X', 'Y', 'C', 'Z' or 'T'.
        
            ind = obj.getDataDimensionNumber(dimensionName);
            
            if isempty(ind)
                dimLength = 1;
            elseif ind > numel(obj.DataSize)
                dimLength = 1;
            else
                dimLength = obj.DataSize(ind);
            end
        end
        
        function dim = getFrameIndexingDimension(obj)
            
            if contains(obj.DataDimensionArrangement, 'Z')
                if contains(obj.DataDimensionArrangement, 'T')
                    dim = strfind(obj.DataDimensionArrangement, 'T');
                else
                    dim = strfind(obj.DataDimensionArrangement, 'Z');
                end
            elseif contains(obj.DataDimensionArrangement, 'T')
                dim = strfind(obj.DataDimensionArrangement, 'T');
            else
                dim = numel(obj.DataDimensionArrangement);
            end
        end
        
        function subs = rearrangeSubs(obj, subs)
            subs = subs(obj.StackDimensionOrder);
        end
        
        function onDataSizeChanged(obj)
            obj.normalizeDimensionInputs()
            obj.rebuildDerivedDimensionState()
        end
        
        function rebuildDerivedDimensionState(obj)
        %rebuildDerivedDimensionState Recompute all dimension-derived state.
        %
        %   DataSize and DataDimensionArrangement are treated as the
        %   source-of-truth provided by adapters and constructors. The
        %   stack-facing properties are derived from those plus the current
        %   StackDimensionArrangement.
            if isempty(obj.DataDimensionArrangement) || isempty(obj.StackDimensionArrangement)
                return
            end

            obj.rebuildStackDimensionOrder()
            obj.rebuildStackSize()
        end

        function normalizeDimensionInputs(obj)
        %normalizeDimensionInputs Validate assumptions for derived state.
            %#ok<MANU>
            % Keep DataSize as the source-of-truth assigned by adapters.
            % Any needed singleton padding is handled when deriving stack
            % state, so we avoid recursive writes through the DataSize
            % setter while refreshing dimensions.
        end

        function newStackArrangement = reconcileStackArrangement(obj, oldValue, newValue)
        %reconcileStackArrangement Preserve visible stack order when possible.
        %
        %   When the data arrangement changes, keep the current stack order
        %   for dimensions that still exist, then append any newly
        %   available dimensions in canonical order.
            %#ok<INUSD>
            currentStackArrangement = obj.StackDimensionArrangement;
            keptDimensions = intersect(currentStackArrangement, newValue, 'stable');
            missingDimensions = setdiff( ...
                obj.getCanonicalStackArrangement(newValue), ...
                keptDimensions, 'stable');
            newStackArrangement = [keptDimensions, missingDimensions];
        end

        function rebuildStackSize(obj)
        %rebuildStackSize Map data-space sizes into stack-space order.
            if isempty(obj.StackDimensionOrder)
                obj.StackSize = [];
                return
            end

            dataSize = obj.DataSize;
            dataSize(dataSize == 0) = 1;

            stackSize = ones(1, numel(obj.StackDimensionOrder));
            nAssignedDims = min(numel(dataSize), numel(obj.StackDimensionOrder));
            targetPositions = obj.StackDimensionOrder(1:nAssignedDims);
            stackSize(targetPositions) = dataSize(1:nAssignedDims);
            obj.StackSize = stackSize;
        end
    end
    
    methods (Static, Access = private)
        
        function arrangement = getCanonicalStackArrangement(dataArrangement)
            arrangement = intersect( ...
                imagestack.data.abstract.ImageStackDataCore.DEFAULT_DIMENSION_ARRANGEMENT, ...
                dataArrangement, 'stable');
        end
        
        function validateDimensionArrangement(dimArrangement, refArrangement)
            
            % Check that dimension arrangement is a char
            msg1 = 'Dimension arrangement must be a character vector';
            assert(ischar(dimArrangement), msg1)
            
            % Check that dimension arrangement is compatible with defaults
            A = imagestack.data.abstract.ImageStackDataCore.DEFAULT_DIMENSION_ARRANGEMENT;
            
            if ~all( ismember(dimArrangement, A) )
                msg2 = sprintf('Dimension arrangement can only contain the letters %s', ...
                strjoin( arrayfun(@(c) sprintf('''%s''',c), A, 'uni', 0), ', ') );
                error('IMAGESTACK:WrongDimensionLetter', msg2) %#ok<SPERR>
            end

            if numel(unique(dimArrangement)) ~= numel(dimArrangement)
                error('IMAGESTACK:InvalidDimensionArrangement', ...
                    'Dimension arrangement "%s" repeats a letter. Each letter of "%s" can appear at most once.', ...
                    dimArrangement, A)
            end
            
            % Check that the dimension arrangement is a permutation of
            % reference dimensions (if reference dimension are given)
            if nargin == 2 && ~isempty(refArrangement)
                isSameLength = numel(dimArrangement) == numel(refArrangement);
                isSameDims = isempty(setdiff(dimArrangement, refArrangement));

                msg3 = sprintf('Dimension arrangement must be a permutation of the reference dimensions: %s', refArrangement);
                assert(isSameLength && isSameDims, msg3)
            end
        end
    end
    
    methods (Static, Access = protected)

        function assertArrangementDescribesSize(dimArrangement, dataSize)
        %assertArrangementDescribesSize Require a letter for every data dimension.
        %
        %   Indexing with fewer subscripts than the data has dimensions
        %   folds the remaining dimensions into the last subscript, so a
        %   short arrangement would read the wrong elements without an
        %   error. Trailing dimensions of length 1 need no letter. Either
        %   input is empty while an object is being constructed.
            if isempty(dimArrangement) || isempty(dataSize)
                return
            end

            numDataDimensions = find(dataSize ~= 1, 1, 'last');
            if ~isempty(numDataDimensions) && numDataDimensions > numel(dimArrangement)
                error('IMAGESTACK:InvalidDimensionArrangement', ...
                    ['Data of size %s has more dimensions than the dimension ', ...
                    'arrangement "%s" describes.'], mat2str(dataSize), dimArrangement)
            end
        end
    end

    methods (Static)
        
        function byteSize = getImageDataByteSize(imageSize, dataType)
            
            switch dataType
                case {'uint8', 'int8', 'logical'}
                    bytesPerPixel = 1;
                case {'uint16', 'int16'}
                    bytesPerPixel = 2;
                case {'uint32', 'int32', 'single'}
                    bytesPerPixel = 4;
                case {'uint64', 'int64', 'double'}
                    bytesPerPixel = 8;
            end
            
            byteSize = prod(imageSize) .* bytesPerPixel;
            
        end
        
        function limits = getImageIntensityLimits(dataType)
            
            switch dataType
                case 'uint8'
                    limits = [0, 2^8-1];
                case 'uint16'
                    limits = [0, 2^16-1];
                case 'uint32'
                    limits = [0, 2^32-1];
                case 'int8'
                    limits = [-2^7, 2^7-1];
                case 'int16'
                    limits = [-2^15, 2^15-1];
                case 'int32'
                    limits = [-2^31, 2^31-1];
                case {'single', 'double'}
                    limits = [0, 1];
            end
        end
    end
end
     
