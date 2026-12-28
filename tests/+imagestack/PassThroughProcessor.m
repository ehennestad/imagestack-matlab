classdef PassThroughProcessor < imagestack.ImageStackProcessor
%PassThroughProcessor ImageStackProcessor for tests: copy images, without results.
%
%   Target selects a target stack that is not valid for the source.

    properties (Constant)
        MethodName = "Copy images"
        Version = "1"
    end

    properties (Transient)
        FailAtPart (1,1) double = NaN
        Target (1,1) string = "matching"    % Or "source", "narrow", "otherClass"
    end

    properties (SetAccess = private)
        NumProcessedParts (1,1) double = 0
    end

    methods
        function obj = PassThroughProcessor(source, options)
            arguments
                source
                options.?imagestack.PassThroughProcessor
            end
            obj@imagestack.ImageStackProcessor(source, options)
        end
    end

    methods (Access = protected)
        function onInitialization(obj)
            stack = obj.SourceStack;
            stackSize = [stack.ImageHeight, stack.ImageWidth, stack.NumChannels, ...
                stack.NumPlanes, stack.NumTimepoints];
            switch obj.Target
                case "source"
                    obj.TargetStack = stack;
                case "narrow"
                    obj.openTargetStack("", stackSize - [0, 1, 0, 0, 0], stack.DataType)
                case "otherClass"
                    obj.openTargetStack("", stackSize, "single")
                otherwise
                    obj.openTargetStack("", stackSize, stack.DataType)
            end
        end

        function [data, result] = processPart(obj, data, part)
            if part.Index == obj.FailAtPart
                error('TEST:PartFailed', 'Part %d failed.', part.Index)
            end
            obj.NumProcessedParts = obj.NumProcessedParts + 1;
            result = [];
        end
    end
end
