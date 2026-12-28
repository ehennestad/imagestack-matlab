classdef TestStackOrderIndexing < matlab.unittest.TestCase
%TestStackOrderIndexing Indexing and size of data stored in another order than the stack.

    methods (Test)
        function testReadUsesStackDimensionOrder(testCase)
            data = reshape(uint16(1:5*4*2*3), [5, 4, 2, 3]);
            array = imagestack.data.MatlabArray(data, ...
                DataDimensionArrangement='YXCT', ...
                StackDimensionArrangement='YXTC');

            expected = ipermute(data(:, :, 2, 3), [1, 2, 4, 3]);
            actual = array(:, :, 3, 2);

            testCase.verifyEqual(actual, expected)
        end

        function testWriteUsesStackDimensionOrder(testCase)
            array = imagestack.data.MatlabArray(zeros(5, 4, 2, 3, 'uint16'), ...
                DataDimensionArrangement='YXCT', ...
                StackDimensionArrangement='YXTC');
            patch = uint16(9 * ones(5, 4));

            array(:, :, 2, 1) = patch;

            testCase.verifyEqual(array.DataArray(:, :, 1, 2), patch)
        end

        function testEndKeywordUsesStackSize(testCase)
            [array, stackOrderData] = createPermutedArray();

            testCase.verifyEqual(array(:, :, end), stackOrderData(:, :, end))
            testCase.verifyEqual(array(end, :, :), stackOrderData(end, :, :))
            testCase.verifyEqual(array(:, end-1, 2:end), stackOrderData(:, end-1, 2:end))

            % The last timepoint of the stack is row 6 of the T-Y-X data.
            framePatch = uint16([101, 102, 103; 104, 105, 106]);
            array(:, :, end) = framePatch;
            testCase.verifyEqual(squeeze(array.DataArray(6, :, :)), framePatch)
        end

        function testEndKeywordOnPropertyValue(testCase)
            array = createPermutedArray();

            testCase.verifyEqual(array.DataSize(end), 3)
            testCase.verifyEqual(array.DataDimensionArrangement(end), 'X')
        end

        function testSizeOfDimensionsBeyondTheStack(testCase)
            array = createPermutedArray();

            testCase.verifyEqual(size(array, 5), 1)
            [numRows, numBeyond] = size(array, [1, 5]);
            testCase.verifyEqual([numRows, numBeyond], [2, 1])
        end

        function testSizeOfNoDimensionsIsEmpty(testCase)
            array = createPermutedArray();

            testCase.verifyEmpty(size(array, []))
        end

        function testLinearIndexCountsInStackOrder(testCase)
            [array, stackOrderData] = createPermutedArray();

            for linearIndex = [1, 2, 7, 20, numel(stackOrderData)]
                testCase.verifyEqual(array(linearIndex), stackOrderData(linearIndex))
            end
            testCase.verifyEqual(array(end), stackOrderData(end))
        end

        function testLinearIndexEqualToColonCharacterCode(testCase)
            % double(':') is 58, and isequal(58, ':') is true.
            data = reshape(uint16(1:(6*4*5)), [6, 4, 5]);
            array = imagestack.data.MatlabArray(data, DataDimensionArrangement='TYX');
            stackOrderData = permute(data, [2, 3, 1]);

            testCase.verifyEqual(array(double(':')), stackOrderData(double(':')))
        end

        function testLinearIndexOutOfRangeNamesNumberOfElements(testCase)
            array = createPermutedArray();

            for linearIndex = [-1, 0, 37]
                try
                    array(linearIndex);
                    testCase.verifyFail(sprintf("Linear index %d must raise an error.", linearIndex))
                catch exception
                    testCase.verifyEqual(exception.identifier, 'IMAGESTACK:LinearIndexOutOfRange')
                    testCase.verifySubstring(exception.message, sprintf('Linear index %d ', linearIndex))
                    testCase.verifySubstring(exception.message, '36')
                end
            end

            % ind2sub converts an integer-class 0 to the subscripts of element 1
            testCase.verifyError(@() array(uint8(0)), 'IMAGESTACK:LinearIndexOutOfRange')
        end

        function testColonReturnsElementsInStackOrder(testCase)
            [array, stackOrderData] = createPermutedArray();

            testCase.verifyEqual(array(:), stackOrderData(:))
        end

        function testLinearIndexVectorIsRejected(testCase)
            array = createPermutedArray();

            testCase.verifyError(@() array([1, 5]), ...
                'IMAGESTACK:LinearIndexingNotSupported')

            mask = false(size(array));
            mask([1, 5]) = true;
            testCase.verifyError(@() array(mask), ...
                "IMAGESTACK:LinearIndexingNotSupported")
        end

        function testAssignmentOutsideSizeIsRejected(testCase)
            % The stack is Y-X-T with sizes 2, 3 and 6.
            [array, stackOrderData] = createPermutedArray();
            longMask = [false(1, 6), true];
            outsideSubs = {{':', ':', 7}, {':', 4, 1}, {3, 1, 1}, {':', ':', longMask}};

            for i = 1:numel(outsideSubs)
                subsText = strjoin(cellfun(@mat2str, outsideSubs{i}, UniformOutput=false), ", ");
                testCase.verifyError(@() assignValue(array, outsideSubs{i}, 0), ...
                    'IMAGESTACK:AssignmentOutOfRange', "Subscripts: " + subsText)
            end
            testCase.verifyEqual(size(array.DataArray), [6, 2, 3])
            testCase.verifyEqual(array(:, :, :), stackOrderData)
        end

        function testAssignmentWithinSizeIsAccepted(testCase)
            [array, expected] = createPermutedArray();
            lastTimepoint = zeros(2, 3, 'uint16');
            longMask = [false(1, 4), true, false, false];

            array(:, :, 6) = lastTimepoint;
            array(:, :, longMask) = lastTimepoint;
            array(:, :, []) = zeros(2, 3, 0, 'uint16');

            expected(:, :, [5, 6]) = 0;
            testCase.verifyEqual(array(:, :, :), expected)
        end

        function testWriteFrameSetOutsideSizeIsRejected(testCase)
            numTimepoints = 6;
            data = zeros(2, 3, numTimepoints, "uint16");
            stack = imagestack.ImageStack(data, DataDimensionArrangement='YXT');
            newImage = ones(2, 3, "uint16");

            testCase.verifyError(@() stack.writeFrameSet(newImage, numTimepoints + 1), ...
                "IMAGESTACK:AssignmentOutOfRange")
            testCase.verifyEqual(size(stack.Data.DataArray), [2, 3, numTimepoints])
        end
    end
end

function assignValue(array, subs, value)
array(subs{:}) = value; %#ok<NASGU>
end

function [array, stackOrderData] = createPermutedArray()
% Data is stored as T-Y-X with sizes 6, 2 and 3. The stack presents Y-X-T.
data = reshape(uint16(1:(6*2*3)), [6, 2, 3]);
array = imagestack.data.MatlabArray(data, DataDimensionArrangement='TYX');
stackOrderData = permute(data, [2, 3, 1]);
end
