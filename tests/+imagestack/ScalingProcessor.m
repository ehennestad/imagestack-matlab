classdef ScalingProcessor < imagestack.ImageStackProcessor
%ScalingProcessor ImageStackProcessor for tests: multiply images by a gain.
%
%   The scaled images are written to a target stack with the class and size
%   of the source. The result of a part is a struct with its mean before
%   scaling. ProcessedParts lists [part, plane iteration, channel iteration]
%   for each call of processPart that returned.

    properties (Constant)
        MethodName = "Scale images"
        Version = "1"
    end

    properties
        Gain (1,1) double = 2
    end

    properties (Transient)
        TargetFilePath (1,1) string = ""        % "" for a target in memory
        TargetArrangement char = ''
        FailAtPart (1,1) double = NaN           % Raise an error in this part
        FailAtCompletion (1,1) logical = false  % Raise an error in onCompletion
    end

    properties (SetAccess = private)
        ProcessedParts (:,3) double = zeros(0, 3)
        ReceivedSizes (:,5) double = zeros(0, 5)
        NumCompletions (1,1) double = 0
    end

    methods
        function obj = ScalingProcessor(source, options)
            arguments
                source
                options.?imagestack.ScalingProcessor
            end
            obj@imagestack.ImageStackProcessor(source, options)
        end

        function options = getOptionsForTest(obj)
            options = obj.getOptions();
        end

        function result = getPartResultForTest(obj, varargin)
            result = obj.getPartResult(varargin{:});
        end
    end

    methods (Access = protected)
        function onInitialization(obj)
            stack = obj.SourceStack;
            stackSize = [stack.ImageHeight, stack.ImageWidth, stack.NumChannels, ...
                stack.NumPlanes, stack.NumTimepoints];
            obj.openTargetStack(obj.TargetFilePath, stackSize, stack.DataType, ...
                DataDimensionArrangement=obj.TargetArrangement)
        end

        function [data, result] = processPart(obj, data, part)
            if part.Index == obj.FailAtPart
                error('TEST:PartFailed', 'Part %d failed.', part.Index)
            end
            obj.ReceivedSizes(end+1, :) = size(data, 1:5);
            result = struct('Mean', mean(double(data), 'all'), 'Timepoints', part.Timepoints(1));
            data = cast(double(data)*obj.Gain, class(data));
            obj.ProcessedParts(end+1, :) = [part.Index, part.IterationZ, part.IterationC];
        end

        function onCompletion(obj)
            if obj.FailAtCompletion
                error('TEST:CompletionFailed', 'onCompletion failed.')
            end
            obj.NumCompletions = obj.NumCompletions + 1;
        end
    end
end
