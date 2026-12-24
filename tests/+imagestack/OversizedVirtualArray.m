classdef OversizedVirtualArray < imagestack.data.VirtualArray
%OversizedVirtualArray Virtual array that reports 1e12 timepoints and opens no file.
%
%   The array is 64-by-64-by-1e12 uint16. A frame cache for 1e11 of its
%   images has more elements than a MATLAB array can have (2^48 - 1), so
%   creating that cache raises MATLAB:pmaxsize on every machine.

    properties (Constant, Hidden)
        FILE_PERMISSION = 'read'
    end

    methods (Access = protected)
        function getFileInfo(obj)
            obj.assignDataSize()
            obj.assignDataType()
        end

        function assignDataSize(obj)
            obj.DataSize = [64, 64, 1e12];
        end

        function assignDataType(obj)
            obj.DataType = 'uint16';
        end

        function createMemoryMap(~)
            % The file path is not opened.
        end
    end

    methods
        function data = readFrames(~, frameIndex)
            data = zeros(64, 64, numel(frameIndex), 'uint16');
        end

        function writeFrames(~, ~, ~)
            % The array is read-only.
        end
    end
end
