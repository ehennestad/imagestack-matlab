classdef BinningProcessor < imagestack.ImageStackProcessor
%BinningProcessor ImageStackProcessor for tests: maximum of consecutive timepoints.
%
%   Leftover timepoints that do not fill a bin are not written. Parts hold
%   whole bins, so no bin is split.

    properties (Constant)
        MethodName = "Bin timepoints"
        Version = "1"
    end

    properties
        BinSize (1,1) double = 2
    end

    methods
        function obj = BinningProcessor(source, options)
            arguments
                source
                options.?imagestack.BinningProcessor
            end
            obj@imagestack.ImageStackProcessor(source, options)
        end
    end

    methods (Access = protected)
        function onInitialization(obj)
            stack = obj.SourceStack;
            obj.openTargetStack("", [stack.ImageHeight, stack.ImageWidth, stack.NumChannels, ...
                stack.NumPlanes, floor(stack.NumTimepoints/obj.BinSize)], stack.DataType)
        end

        function chunkLength = adjustChunkLength(obj, chunkLength)
            chunkLength = max(1, floor(chunkLength/obj.BinSize))*obj.BinSize;
        end

        function timepoints = getTargetIndices(obj, part)
            numBins = floor(numel(part.Timepoints)/obj.BinSize);
            timepoints = (part.Timepoints(1)-1)/obj.BinSize + (1:numBins);
        end

        function [binned, result] = processPart(obj, data, part)
            numBins = numel(part.TargetTimepoints);
            data = data(:, :, :, :, 1:numBins*obj.BinSize);
            data = reshape(data, [size(data, 1:4), obj.BinSize, numBins]);
            binned = reshape(max(data, [], 5), [size(data, 1:4), numBins]);
            result = [];
        end
    end
end
