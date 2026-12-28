classdef FrameMeanProcessor < imagestack.ImageStackProcessor
%FrameMeanProcessor ImageStackProcessor for tests: mean of each timepoint.
%
%   There is no target stack. The result of a part has one row per timepoint
%   and one column per channel and plane of the iteration.

    properties (Constant)
        MethodName = "Frame means"
        Version = "1"
    end

    properties
        CustomOption = []
    end

    properties (Transient)
        ReturnImages (1,1) logical = false
        SumParts (1,1) logical = false      % Merge by adding the parts
    end

    methods
        function obj = FrameMeanProcessor(source, options)
            arguments
                source
                options.?imagestack.FrameMeanProcessor
            end
            obj@imagestack.ImageStackProcessor(source, options)
        end
    end

    methods (Access = protected)
        function [data, result] = processPart(obj, data, ~)
            frameMeans = mean(double(data), [1, 2]);
            result = reshape(frameMeans, [], size(data, 5))';
            if ~obj.ReturnImages
                data = [];
            end
        end

        function merged = mergeResults(obj, partResults)
            merged = mergeResults@imagestack.ImageStackProcessor(obj, partResults);
            if obj.SumParts
                merged = sum(merged, 'all');
            end
        end
    end
end
