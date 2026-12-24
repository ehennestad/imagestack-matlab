classdef TestMatlabArray < matlab.unittest.TestCase

    methods (Test)
        function testConstructMatlabArray(testCase)
            data = zeros(8, 6, 4, 'uint16');
            array = imagestack.data.MatlabArray(data, Description="smoke");

            testCase.verifyEqual(size(array), [8, 6, 4])
            testCase.verifyEqual(string(array.Description), "smoke")
            testCase.verifyEqual(array.DataDimensionArrangement, 'YXT')
            testCase.verifyEqual(array.StackDimensionArrangement, 'YXT')
        end

        function testClassReturnsClassName(testCase)
            array = imagestack.data.MatlabArray(zeros(5, 4, 3, 'uint16'));

            testCase.verifyEqual(class(array), 'imagestack.data.MatlabArray')
        end

        function testCustomDimensionArrangement(testCase)
            data = rand(5, 4, 3);
            array = imagestack.data.MatlabArray(data, ...
                DataDimensionArrangement='YXC');

            testCase.verifyEqual(array.DataDimensionArrangement, 'YXC')
            testCase.verifyEqual(array.StackDimensionArrangement, 'YXC')
        end

        function testWholeStackWriteConvertsToClassOfArray(testCase)
            % 500 saturates at 255 in uint8, as in a write to one timepoint.
            newData = 500 * ones(4, 4, 3, 'uint16');
            stack = imagestack.ImageStack(zeros(4, 4, 3, 'uint8'), ...
                'DataDimensionArrangement', 'YXT');

            stack.writeFrameSet(newData, 'all')

            testCase.verifyEqual(stack.getFrameSet('all'), 255 * ones(4, 4, 3, 'uint8'))
            testCase.verifyEqual(stack.DataType, 'uint8')
        end

        function testAssignScalarToWholeStackFillsArray(testCase)
            array = imagestack.data.MatlabArray(zeros(4, 5, 3, 'uint8'));

            array(:, :, :) = 7;

            testCase.verifyEqual(array.DataArray, 7 * ones(4, 5, 3, 'uint8'))
        end

        function testWholeStackWriteOfOtherSizeIsRejected(testCase)
            array = imagestack.data.MatlabArray(zeros(4, 5, 3));

            testCase.verifyError(@() writeAll(array, ones(4, 5, 9)), ...
                'MATLAB:subsassigndimmismatch')
            testCase.verifyEqual(size(array.DataArray), [4, 5, 3])
        end
    end
end

function writeAll(array, data)
array(:, :, :) = data; %#ok<NASGU>
end
