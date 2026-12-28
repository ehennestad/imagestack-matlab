classdef ProcessorTestHelpers
%ProcessorTestHelpers Test data and reads shared by the processor tests.

    properties (Constant)
        % Every dimension has another length, so that a swapped dimension
        % changes the size: Y=5, X=7, C=2, Z=3, T=11.
        STACK_SIZE = [5, 7, 2, 3, 11]
    end

    methods (Static)
        function data = createData()
        %createData Image data in the order YXCZT with distinct values.
            stackSize = imagestack.ProcessorTestHelpers.STACK_SIZE;
            data = reshape(uint16(1:prod(stackSize)), stackSize);
        end

        function [stack, data] = createStack(arrangement, options)
        %createStack Stack with a data arrangement, and its data as YXCZT.
        %
        %   A dimension that the arrangement lacks has length 1.
            arguments
                arrangement (1,:) char = 'YXCZT'
                options.FilePath (1,1) string = ""      % "" for a stack in memory
                options.StackArrangement char = ''
                options.Offset (1,1) uint16 = 0         % Added to the data
            end
            letters = 'YXCZT';
            subs = repmat({1}, 1, 5);
            subs(ismember(letters, arrangement)) = {':'};
            data = imagestack.ProcessorTestHelpers.createData();
            data = data(subs{:}) + options.Offset;

            [~, dimensions] = ismember(arrangement, letters);
            permutation = [dimensions, setdiff(1:5, dimensions)];
            arranged = permute(data, permutation);

            stackOptions = {'DataDimensionArrangement', arrangement};
            if ~isempty(options.StackArrangement)
                stackOptions = [stackOptions, ...
                    {'StackDimensionArrangement', options.StackArrangement}];
            end
            if options.FilePath == ""
                stack = imagestack.ImageStack(arranged, stackOptions{:});
            else
                backend = imagestack.virtual.Binary(char(options.FilePath), ...
                    size(arranged, 1:numel(arrangement)), class(arranged), stackOptions{:});
                stack = imagestack.ImageStack(backend);
                subs = repmat({':'}, 1, numel(arrangement));
                [~, order] = ismember(stack.DimensionOrder, arrangement);
                stack.Data(subs{:}) = permute(arranged, order);
            end
        end

        function data = readAll(stack)
        %readAll All images of a stack as YXCZT.
            subs = repmat({':'}, 1, numel(stack.DimensionOrder));
            data = stack.Data(subs{:});
            [~, dimensions] = ismember(stack.DimensionOrder, 'YXCZT');
            data = ipermute(data, [dimensions, setdiff(1:5, dimensions)]);
        end
    end
end
