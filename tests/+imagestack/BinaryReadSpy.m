classdef BinaryReadSpy < imagestack.virtual.Binary
%BinaryReadSpy Binary array that records the indices passed to readFrames.
%
%   FrameIndicesRead lists, in call order, the indices along the cached
%   dimension that were read from the file. One index is one image in a
%   YXT file and one timepoint with all its channels in a YXCT file.

    properties (SetAccess = private)
        FrameIndicesRead (1,:) double = []
    end

    methods
        function data = readFrames(obj, frameInd)
            obj.FrameIndicesRead = [obj.FrameIndicesRead, frameInd];
            data = readFrames@imagestack.virtual.Binary(obj, frameInd);
        end

        function clearRecord(obj)
            obj.FrameIndicesRead = [];
        end
    end
end
