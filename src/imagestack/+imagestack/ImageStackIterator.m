classdef ImageStackIterator < handle
%ImageStackIterator Iterate over the channels and planes of an image stack.
%
%   iterator = imagestack.ImageStackIterator(numChannels, numPlanes) creates
%   an iterator for a stack with the given number of channels and planes.
%
%   iterator = imagestack.ImageStackIterator(___, Name=Value) sets the modes:
%
%       ChannelProcessingMode   "serial" (default) gives one channel per
%                               iteration, PrimaryChannel first and then the
%                               others in increasing order. "batch" gives all
%                               channels in one iteration. "single" gives
%                               PrimaryChannel only.
%       PlaneProcessingMode     "serial" (default) gives one plane per
%                               iteration. "batch" gives all planes in one.
%       PrimaryChannel          Channel number, 1 by default.
%
%   Every combination of a channel iteration and a plane iteration is
%   visited once. Planes change fastest.
%
%   Example:
%       iterator = imagestack.ImageStackIterator(2, 4, PlaneProcessingMode="batch");
%       while iterator.hasMore()
%           iterator.next()
%           disp(iterator.CurrentChannel)   % 1, then 2
%           disp(iterator.CurrentPlane)     % 1:4 in both iterations
%       end
%
%   See also imagestack.ImageStackProcessor

    properties
        ChannelProcessingMode (1,1) string ...
            {mustBeMember(ChannelProcessingMode, ["single", "serial", "batch"])} = "serial"
        PrimaryChannel (1,1) double = 1
        PlaneProcessingMode (1,1) string ...
            {mustBeMember(PlaneProcessingMode, ["serial", "batch"])} = "serial"
    end

    properties (SetAccess = immutable)
        NumChannels (1,1) double = 1
        NumPlanes (1,1) double = 1
    end

    properties (SetAccess = private)
        CurrentChannel = []                     % Channel numbers of the current iteration
        CurrentPlane = []                       % Plane numbers of the current iteration
        CurrentIterationC (1,1) double = 0      % 0 before the first call of next
        CurrentIterationZ (1,1) double = 0      % 0 before the first call of next
    end

    properties (Dependent, SetAccess = private)
        ChannelIterations       % Cell array with the channel numbers of each channel iteration
        PlaneIterations         % Cell array with the plane numbers of each plane iteration
        CurrentIteration        % 0 before the first call of next
        NumIterations
        NumIterationsC
        NumIterationsZ
    end

    methods
        function obj = ImageStackIterator(numChannels, numPlanes, options)
            arguments
                numChannels (1,1) double {mustBeInteger, mustBePositive} = 1
                numPlanes (1,1) double {mustBeInteger, mustBePositive} = 1
                options.?imagestack.ImageStackIterator
            end
            obj.NumChannels = numChannels;
            obj.NumPlanes = numPlanes;
            for name = string(fieldnames(options))'
                obj.(name) = options.(name);
            end
        end

        function [iterationZ, iterationC] = next(obj)
        %next Move to the next iteration.
        %
        %   [iterationZ, iterationC] = next(obj) also returns the number of
        %   the plane iteration and of the channel iteration.
            if ~obj.hasMore()
                error('IMAGESTACK:NoMoreIterations', ...
                    'All %d iterations are done. Call reset to start again.', obj.NumIterations)
            end

            [iterationZ, iterationC] = ind2sub( ...
                [obj.NumIterationsZ, obj.NumIterationsC], obj.CurrentIteration + 1);
            obj.CurrentIterationZ = iterationZ;
            obj.CurrentIterationC = iterationC;
            obj.CurrentChannel = obj.ChannelIterations{iterationC};
            obj.CurrentPlane = obj.PlaneIterations{iterationZ};
        end

        function tf = hasMore(obj)
        %hasMore True if next can be called again.
            tf = obj.CurrentIteration < obj.NumIterations;
        end

        function reset(obj)
        %reset Go back to the state before the first call of next.
            obj.CurrentIterationC = 0;
            obj.CurrentIterationZ = 0;
            obj.CurrentChannel = [];
            obj.CurrentPlane = [];
        end
    end

    methods % Set and get methods
        function set.ChannelProcessingMode(obj, newValue)
            obj.assertNotRunning()
            obj.ChannelProcessingMode = newValue;
        end

        function set.PrimaryChannel(obj, newValue)
            obj.assertNotRunning()
            obj.assertValidChannel(newValue)
            obj.PrimaryChannel = newValue;
        end

        function set.PlaneProcessingMode(obj, newValue)
            obj.assertNotRunning()
            obj.PlaneProcessingMode = newValue;
        end

        function value = get.ChannelIterations(obj)
            channels = 1:obj.NumChannels;
            switch obj.ChannelProcessingMode
                case "single"
                    value = {obj.PrimaryChannel};
                case "serial"
                    otherChannels = channels(channels ~= obj.PrimaryChannel);
                    value = num2cell([obj.PrimaryChannel, otherChannels]);
                case "batch"
                    value = {channels};
            end
        end

        function value = get.PlaneIterations(obj)
            planes = 1:obj.NumPlanes;
            switch obj.PlaneProcessingMode
                case "serial"
                    value = num2cell(planes);
                case "batch"
                    value = {planes};
            end
        end

        function value = get.CurrentIteration(obj)
            if obj.CurrentIterationC == 0
                value = 0;
            else
                value = (obj.CurrentIterationC-1)*obj.NumIterationsZ + obj.CurrentIterationZ;
            end
        end

        function value = get.NumIterations(obj)
            value = obj.NumIterationsC*obj.NumIterationsZ;
        end

        function value = get.NumIterationsC(obj)
            value = numel(obj.ChannelIterations);
        end

        function value = get.NumIterationsZ(obj)
            value = numel(obj.PlaneIterations);
        end
    end

    methods (Access = private)
        function assertNotRunning(obj)
            if obj.CurrentIterationC > 0
                error('IMAGESTACK:IteratorRunning', ...
                    'The iterator is running. Call reset before changing its modes.')
            end
        end

        function assertValidChannel(obj, channel)
            if ~ismember(channel, 1:obj.NumChannels)
                error('IMAGESTACK:InvalidPrimaryChannel', ...
                    'PrimaryChannel is %g. It must be an integer from 1 to %d, the number of channels.', ...
                    channel, obj.NumChannels)
            end
        end
    end
end
