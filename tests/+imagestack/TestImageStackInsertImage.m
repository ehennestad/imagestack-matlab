classdef TestImageStackInsertImage < matlab.unittest.TestCase
%TestImageStackInsertImage Inserting timepoints into in-memory stacks.

    methods (Test)
        function testAppendToSingleImageCreatesTimeSeries(testCase)
            first = reshape(uint8(1:20), [4, 5]);
            second = first + 100;
            stack = imagestack.ImageStack(first, 'DataDimensionArrangement', 'YX');

            stack.insertImage(second)

            testCase.verifyEqual(stack.DataDimensionOrder, 'YXT')
            testCase.verifyEqual(stack.NumTimepoints, 2)
            testCase.verifyEqual(stack.getFrameSet('all'), cat(3, first, second))
        end

        function testPrependToSingleImage(testCase)
            first = reshape(uint8(1:20), [4, 5]);
            second = first + 100;
            stack = imagestack.ImageStack(first, 'DataDimensionArrangement', 'YX');

            stack.insertImage(second, 1)

            testCase.verifyEqual(stack.getFrameSet('all'), cat(3, second, first))
        end

        function testInsertInsideTimeSeriesUpdatesDataAndMetadata(testCase)
            data = reshape(uint8(1:(4*5*3)), [4, 5, 3]);
            inserted = 200 * ones(4, 5, 'uint8');
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXT');

            stack.insertImage(inserted, 2)

            expected = cat(3, data(:, :, 1), inserted, data(:, :, 2:3));
            testCase.verifyEqual(stack.getFrameSet('all'), expected)
            testCase.verifyEqual(stack.MetaData.SizeT, 4)
            testCase.verifyEqual(stack.MetaData.Size, [4, 5, 4])
        end

        function testInsertSeveralTimepointsAtOnce(testCase)
            data = reshape(uint8(1:(4*5*3)), [4, 5, 3]);
            inserted = cat(3, 200 * ones(4, 5, "uint8"), 201 * ones(4, 5, "uint8"));
            stack = imagestack.ImageStack(data, "DataDimensionArrangement", "YXT");

            stack.insertImage(inserted, 2)

            expected = cat(3, data(:, :, 1), inserted, data(:, :, 2:3));
            testCase.verifyEqual(stack.getFrameSet("all"), expected)
            testCase.verifyEqual(stack.MetaData.SizeT, 5)
        end

        function testInsertTimepointBlockIntoSingleImage(testCase)
            first = reshape(uint8(1:20), [4, 5]);
            inserted = cat(3, first + 100, first + 101, first + 102);
            stack = imagestack.ImageStack(first, "DataDimensionArrangement", "YX");

            stack.insertImage(inserted)

            testCase.verifyEqual(stack.DataDimensionOrder, 'YXT')
            testCase.verifyEqual(stack.getFrameSet("all"), cat(3, first, inserted))
            testCase.verifyEqual(stack.MetaData.SizeT, 4)
        end

        function testAppendToEmptyTimeSeries(testCase)
            inserted = reshape(uint8(1:20), [4, 5]);
            stack = imagestack.ImageStack(zeros(4, 5, 0, "uint8"), "DataDimensionArrangement", "YXT");

            stack.insertImage(inserted)

            testCase.verifyEqual(stack.NumTimepoints, 1)
            testCase.verifyEqual(stack.getFrameSet("all"), inserted)
        end

        function testAppendToSeriesWithOneMultiChannelTimepoint(testCase)
            % The data has size [4 5 2], with no entry for the T of YXCT.
            first = reshape(uint8(1:40), [4, 5, 2]);
            inserted = first + 100;
            stack = imagestack.ImageStack(first, "DataDimensionArrangement", "YXCT");

            stack.insertImage(inserted)

            testCase.verifyEqual(stack.NumTimepoints, 2)
            testCase.verifyEqual(stack.getFrameSet("all", "extended"), cat(4, first, inserted))
        end

        function testInsertWithIndexOfIntegerClass(testCase)
            % 300 timepoints do not fit in the class of the index.
            data = zeros(2, 2, 300, "uint8");
            inserted = ones(2, 2, "uint8");
            stack = imagestack.ImageStack(data, "DataDimensionArrangement", "YXT");

            stack.insertImage(inserted, uint8(2))

            testCase.verifyEqual(stack.NumTimepoints, 301)
            testCase.verifyEqual(stack.getFrameSet(2), inserted)
        end

        function testAppendMultiChannelTimepoint(testCase)
            data = zeros(4, 5, 2, 3, 'uint8');
            inserted = ones(4, 5, 2, 'uint8');
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXCT');

            stack.insertImage(inserted)

            testCase.verifyEqual(stack.NumChannels, 2)
            testCase.verifyEqual(stack.NumTimepoints, 4)
            testCase.verifyEqual(stack.getFrameSet(4, 'extended'), inserted)
        end

        function testAppendColorImageToColorImageCreatesTimeSeries(testCase)
            first = zeros(4, 5, 3, 'uint8');
            second = ones(4, 5, 3, 'uint8');
            stack = imagestack.ImageStack(first, 'DataDimensionArrangement', 'YXC');

            stack.insertImage(second)

            testCase.verifyEqual(stack.DataDimensionOrder, 'YXCT')
            testCase.verifyEqual(stack.NumChannels, 3)
            testCase.verifyEqual(stack.NumTimepoints, 2)
        end

        function testGrayscaleImageIsNotAddedAsChannelOfColorImage(testCase)
            stack = imagestack.ImageStack(zeros(4, 5, 3, 'uint8'), ...
                'DataDimensionArrangement', 'YXC');

            testCase.verifyError(@() stack.insertImage(ones(4, 5, 'uint8')), ...
                'IMAGESTACK:InsertSizeMismatch')
            testCase.verifyEqual(stack.NumChannels, 3)
        end

        function testInsertRejectsMismatchedImageSize(testCase)
            stack = imagestack.ImageStack(zeros(4, 5, 3, 'uint8'), ...
                'DataDimensionArrangement', 'YXT');

            testCase.verifyError(@() stack.insertImage(ones(5, 4, 'uint8')), ...
                'IMAGESTACK:InsertSizeMismatch')
        end

        function testInsertRejectsImageOfAnotherClass(testCase)
            data = reshape((1:(4*5*3)) / 100, [4, 5, 3]);
            stack = imagestack.ImageStack(data, "DataDimensionArrangement", "YXT");
            imageData = 500 * ones(4, 5, "uint16");

            testCase.verifyError(@() stack.insertImage(imageData, 2), ...
                "IMAGESTACK:InsertClassMismatch")
            testCase.verifyEqual(stack.getFrameSet("all"), data)
        end

        function testInsertRejectsIndexOutOfRange(testCase)
            stack = imagestack.ImageStack(zeros(4, 5, 3, 'uint8'), ...
                'DataDimensionArrangement', 'YXT');
            imageData = ones(4, 5, 'uint8');

            for invalidIndex = [0, 5, 1.5]
                testCase.verifyError(@() stack.insertImage(imageData, invalidIndex), ...
                    'IMAGESTACK:InsertIndexOutOfRange')
            end
            testCase.verifyEqual(stack.NumTimepoints, 3)
        end

        function testInsertRejectsPermutedDataOrder(testCase)
            % The backend stores X-Y-T while the stack presents Y-X-T.
            stack = imagestack.ImageStack(zeros(5, 4, 3, 'uint8'), ...
                'DataDimensionArrangement', 'XYT');

            testCase.verifyError(@() stack.insertImage(ones(4, 5, 'uint8')), ...
                'IMAGESTACK:InsertNotSupported')
        end

        function testBackendInsertsAlongTimeWhenTimeIsNotLast(testCase)
            % Data order Y-X-T-C with 2 timepoints and 3 channels.
            backend = imagestack.data.MatlabArray(zeros(4, 5, 2, 3, 'uint8'), ...
                DataDimensionArrangement='YXTC');
            timepoint = ones(4, 5, 1, 3, 'uint8');

            backend.insertImageData(timepoint, 3)

            testCase.verifyEqual(backend.DataSize, [4, 5, 3, 3])
            testCase.verifyEqual(backend.DataArray(:, :, 3, :), timepoint)
            testCase.verifyEqual(backend.MetaData.SizeT, 3)
            testCase.verifyEqual(backend.MetaData.SizeC, 3)
        end
    end
end
