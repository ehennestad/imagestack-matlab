classdef TestImageStack < matlab.unittest.TestCase

    methods (Test)
        function testConstructImageStackFromArray(testCase)
            data = reshape(uint16(1:60), [5, 4, 3]);
            stack = imagestack.ImageStack(data, Name='ExampleStack');

            testCase.verifyEqual(stack.Name, 'ExampleStack')
            testCase.verifyEqual(size(stack), [5, 4, 3])
            testCase.verifyEqual(stack.DataDimensionOrder, 'YXC')
            testCase.verifyEqual(stack.NumChannels, 3)
        end

        function testSelectionEqualToColonCharacterCode(testCase)
            % double(':') is 58, and isequal(58, ':') is true.
            numPlanes = 60;
            data = reshape(uint16(1:(2*2*numPlanes*3)), [2, 2, numPlanes, 3]);
            planeStack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXZT');
            channelStack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXCT');

            planeStack.CurrentPlane = double(':');
            channelStack.CurrentChannel = double(':');

            testCase.verifyEqual(planeStack.getFrameSet(1), data(:, :, 58, 1))
            testCase.verifyEqual(channelStack.getFrameSet(1), data(:, :, 58, 1))

            planeStack.writeFrameSet(zeros(2, 2, "uint16"), 1)

            expectedData = data;
            expectedData(:, :, 58, 1) = 0;
            testCase.verifyEqual(planeStack.getFullImage(), expectedData)
        end

        function testColonSelectsAllPlanes(testCase)
            data = reshape(uint16(1:(2*2*4*3)), [2, 2, 4, 3]);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXZT');

            stack.CurrentPlane = ':';
            testCase.verifyEqual(stack.getFrameSet(2), data(:, :, :, 2))

            stack.CurrentPlane = ":";
            testCase.verifyEqual(stack.getFrameSet(2), data(:, :, :, 2))
        end

        function testTextSelectionOtherThanColonIsRejected(testCase)
            % double('3') is 51, a valid plane and channel of this data.
            data = zeros(2, 2, 60, 3, "uint16");
            stack = imagestack.ImageStack(data, DataDimensionArrangement='YXZT');

            for selection = {"3", '3', "all"}
                testCase.verifyError(@() setSelection(stack, "CurrentPlane", selection{1}), ...
                    "IMAGESTACK:InvalidSelection")
                testCase.verifyError(@() setSelection(stack, "CurrentChannel", selection{1}), ...
                    "IMAGESTACK:InvalidSelection")
            end
            testCase.verifyError( ...
                @() imagestack.ImageStack(data, DataDimensionArrangement='YXZT', CurrentPlane="all"), ...
                "IMAGESTACK:InvalidSelection")

            % A rejected selection leaves the previous one in place.
            testCase.verifyEqual(stack.CurrentPlane, 1)
            testCase.verifyEqual(stack.CurrentChannel, 1)
        end

        function testGetFrameSetUsesCurrentSelections(testCase)
            data = reshape(1:120, [5, 4, 2, 3]);
            stack = imagestack.ImageStack(data, CurrentChannel=2);

            frame = stack.getFrameSet(1);

            testCase.verifyEqual(size(frame), [5, 4])
            testCase.verifyEqual(frame, data(:, :, 2, 1))
        end

        function testTextFrameIndexOtherThanKeywordIsRejected(testCase)
            % The stack has 60 timepoints, so the character code of '3'
            % (51) is a valid index.
            data = repmat(reshape(uint8(1:60), 1, 1, 60), 5, 4);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXT');

            for frameInd = {'3', "3", '12', 'ALL', "", ["1", "2"]}
                testCase.verifyError(@() stack.getFrameSet(frameInd{1}), ...
                    'IMAGESTACK:InvalidFrameIndex')
                testCase.verifyError(@() stack.getFrameSetSize(frameInd{1}), ...
                    'IMAGESTACK:InvalidFrameIndex')
                testCase.verifyError(@() stack.writeFrameSet(data(:, :, 1), frameInd{1}), ...
                    'IMAGESTACK:InvalidFrameIndex')
            end
            testCase.verifyError(@() stack.writeFrameSet(data, 'cache'), ...
                'IMAGESTACK:InvalidFrameIndex')
        end

        function testColonAndAllSelectEveryFrame(testCase)
            data = reshape(uint8(1:60), [5, 4, 3]);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXT');

            for frameInd = {':', ":", 'all', "all"}
                stack.writeFrameSet(data + 1, frameInd{1})
                testCase.verifyEqual(stack.getFrameSet(frameInd{1}), data + 1)
                testCase.verifyEqual(stack.getFrameSetSize(frameInd{1}), size(data))
                stack.writeFrameSet(data)
            end
        end
    end
end

function setSelection(stack, propertyName, selection)
stack.(propertyName) = selection;
end
