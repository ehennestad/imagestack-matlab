classdef TestImageStackAxisResolution < matlab.unittest.TestCase
%TestImageStackAxisResolution Axis resolution in the ImageStack front end.
%
%   Covers stacks without a T dimension, chunking along C and Z, and
%   backends whose data dimension order differs from the stack order.

    methods (Test)
        function testStackWithoutTimeIsIndexedAlongPlanes(testCase)
            data = reshape(uint8(1:(5*4*6)), [5, 4, 6]);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXZ');

            testCase.verifyEqual(stack.NumPlanes, 6)
            testCase.verifyEqual(stack.NumTimepoints, 1)
            testCase.verifyEqual(stack.getFrameSet(2:3), data(:, :, 2:3))
        end

        function testStackWithoutTimeAndPlanesIsIndexedAlongChannels(testCase)
            data = reshape(uint8(1:(5*4*3)), [5, 4, 3]);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXC');

            testCase.verifyEqual(stack.NumChannels, 3)
            testCase.verifyEqual(stack.getFrameSet(2), data(:, :, 2))
        end

        function testNumFramesFollowsNansenFormula(testCase)
            % Selected channels times selected planes times timepoints.
            stack = imagestack.ImageStack(zeros(5, 4, 2, 3, 7, 'uint8'), ...
                'DataDimensionArrangement', 'YXCZT');

            testCase.verifyEqual(stack.NumFrames, 7)

            stack.CurrentChannel = 1:2;
            stack.CurrentPlane = ':';
            testCase.verifyEqual(stack.NumFrames, 2 * 3 * 7)
        end

        function testSingleTimepointSeriesKeepsTimeAxis(testCase)
            % size() drops the trailing singleton, so DataSize is [5, 4]
            % while the arrangement has three letters.
            imageData = reshape(uint8(1:20), [5, 4, 1]);
            stack = imagestack.ImageStack(imageData, 'DataDimensionArrangement', 'YXT');

            testCase.verifyEqual(stack.NumTimepoints, 1)
            testCase.verifyEqual(stack.NumFrames, 1)
            testCase.verifyEqual(stack.getFrameSet(1), imageData)
        end

        function testEmptyTimeSeriesHasNoTimepoints(testCase)
            stack = imagestack.ImageStack(zeros(5, 4, 0, "uint8"), "DataDimensionArrangement", "YXT");

            testCase.verifyEqual(stack.NumTimepoints, 0)
            testCase.verifyEqual(stack.NumFrames, 0)
        end

        function testFrameSetSizeOfEmptyAndSingletonDimensions(testCase)
            % Each size is checked against the array that getFrameSet returns.
            dataSizes = {[5, 4, 0], [5, 4, 2, 0], [5, 4, 0, 1], [5, 4, 1, 3], [5, 4, 2, 1], [5, 4]};
            arrangements = ["YXT", "YXCT", "YXTC", "YXCT", "YXCT", "YX"];

            for i = 1:numel(dataSizes)
                stack = imagestack.ImageStack(zeros(dataSizes{i}, "uint8"), ...
                    "DataDimensionArrangement", char(arrangements(i)));

                for mode = ["standard", "extended"]
                    testCase.verifyEqual(stack.getFrameSetSize("all", mode), ...
                        size(stack.getFrameSet("all", mode)), ...
                        sprintf("%s data of size %s, %s mode", arrangements(i), ...
                        mat2str(dataSizes{i}), mode))
                end
            end
        end

        function testSingleImageAcceptsOnlyIndexOne(testCase)
            imageData = reshape(uint8(1:20), [5, 4]);
            stack = imagestack.ImageStack(imageData, 'DataDimensionArrangement', 'YX');

            testCase.verifyEqual(stack.NumFrames, 1)
            testCase.verifyEqual(stack.getFrameSet(1), imageData)
            testCase.verifyEqual(stack.getFrameSet('all'), imageData)
            testCase.verifyEqual(stack.getFrameSetSize(1), [5, 4])
            testCase.verifyError(@() stack.getFrameSet(2), ...
                'IMAGESTACK:FrameIndexOutOfRange')
        end

        function testSingleImageProjectsToItself(testCase)
            imageData = reshape(uint8(1:20), [5, 4]);
            stack = imagestack.ImageStack(imageData, "DataDimensionArrangement", "YX");

            testCase.verifyEqual(stack.getProjection("max"), imageData)
            testCase.verifyEqual(stack.getFullProjection("mean"), imageData)
        end

        function testGetChunkAlongPlaneAxisOfVolumeTimeSeries(testCase)
            data = reshape(uint16(1:(3*2*4*5)), [3, 2, 4, 5]);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXZT');

            testCase.verifyEqual(stack.getChunk(1, 2, 'Z'), data(:, :, 1:2, :))
            testCase.verifyEqual(stack.getChunk(2, 3, 'Z'), data(:, :, 4, :))
            testCase.verifyEqual(stack.getChunk(2, 2, 'T'), data(:, :, :, 3:4))
        end

        function testGetChunkAlongChannelAxis(testCase)
            data = reshape(uint16(1:(3*2*4*5)), [3, 2, 4, 5]);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXCT');

            testCase.verifyEqual(stack.getChunk(2, 3, 'C'), data(:, :, 4, :))
        end

        function testGetChunkOfStackWithoutChunkAxisIsWholeStack(testCase)
            data = reshape(uint8(1:(5*4*6)), [5, 4, 6]);
            stack = imagestack.ImageStack(data, "DataDimensionArrangement", "YXZ");

            testCase.verifyEqual(stack.getChunk(1, 2, "T"), data)
        end

        function testGetChunkSizeOfStackWithoutChunkAxisIsFullSize(testCase)
            stack = imagestack.ImageStack(zeros(5, 4, 6, "uint8"), ...
                "DataDimensionArrangement", "YXZ");
            bytesPerPlane = 5 * 4; % uint8

            chunkSize = stack.getChunkSize(2 * bytesPerPlane, "T");

            testCase.verifyEqual(chunkSize, [5, 4, 6])
        end

        function testChunkMethodsDefaultToPlanesWithoutTime(testCase)
            data = reshape(uint8(1:(5*4*6)), [5, 4, 6]);
            stack = imagestack.ImageStack(data, "DataDimensionArrangement", "YXZ");
            bytesPerPlane = 5 * 4; % uint8

            [chunks, numChunks] = stack.getChunkedFrameIndices(4);
            testCase.verifyEqual(chunks, {1:4, 5:6})
            for i = 1:numChunks
                testCase.verifyEqual(stack.getChunk(i, 4), stack.getFrameSet(chunks{i}))
            end
            testCase.verifyEqual(stack.getMovingWindowFrameIndices(5, 3), 4:6)
            testCase.verifyEqual(stack.getChunkSize(2 * bytesPerPlane), [5, 4, 2])
            testCase.verifyEqual(stack.chooseChunkLength(), 6)
        end

        function testChunkMethodsDefaultToChannelsWithoutTimeAndPlanes(testCase)
            data = reshape(uint8(1:(5*4*3)), [5, 4, 3]);
            stack = imagestack.ImageStack(data, "DataDimensionArrangement", "YXC");

            testCase.verifyEqual(stack.getChunkedFrameIndices(2), {1:2, 3})
            testCase.verifyEqual(stack.getChunk(2, 2), data(:, :, 3))
        end

        function testChunkMethodsTreatSingleImageAsOneChunk(testCase)
            imageData = reshape(uint8(1:20), [5, 4]);
            stack = imagestack.ImageStack(imageData, "DataDimensionArrangement", "YX");

            testCase.verifyEqual(stack.getChunkedFrameIndices(2), {1})
            testCase.verifyEqual(stack.getChunk(1), imageData)
        end

        function testGetChunkSizeWithPermutedDataOrder(testCase)
            stack = createPermutedStack();
            bytesPerPixel = 2; % uint16
            bytesPerTimepoint = 5 * 4 * 2 * bytesPerPixel; % Y * X * Z
            numTimepoints = 3;

            chunkSize = stack.getChunkSize(numTimepoints * bytesPerTimepoint, 'T');

            testCase.verifyEqual(chunkSize, [5, 4, 2, 3])
        end

        function testExtendedReadWithPermutedDataOrder(testCase)
            [stack, stackOrderData] = createPermutedStack();

            testCase.verifyEqual(stack.getFullImage(), stackOrderData)
            testCase.verifyEqual(stack.getFrameSet(1:3, 'extended'), ...
                stackOrderData(:, :, :, 1:3))
            testCase.verifyEqual(stack.getFrameSetSize(1:3, 'extended'), ...
                size(stack.getFrameSet(1:3, 'extended')))
            testCase.verifyEqual(stack.getFrameSetSize('all', 'extended'), ...
                size(stackOrderData))
        end

        function testReadsWithTimeStoredFirst(testCase)
            % T-Y-X data shown as Y-X-T is a cyclic permutation. Unlike a
            % swap of two dimensions, it differs from its inverse.
            backendData = reshape(uint16(1:(6*5*4)), [6, 5, 4]);
            stack = imagestack.ImageStack(backendData, "DataDimensionArrangement", "TYX");
            stackOrderData = permute(backendData, [2, 3, 1]);

            testCase.verifyEqual(stack.DimensionOrder, 'YXT')
            testCase.verifyEqual(stack.getFullImage(), stackOrderData)
            testCase.verifyEqual(stack.getFrameSet(2:3, "extended"), stackOrderData(:, :, 2:3))
            testCase.verifyEqual(stack.getFrameSetSize(2:3, "extended"), [5, 4, 2])
            testCase.verifyEqual(stack.getProjection("max", [], "T", "extended"), ...
                max(stackOrderData, [], 3))
        end

        function testExtendedReadOfFileWithPermutedDataOrder(testCase)
            % The file stores Y-X-T-Z (6 timepoints, 2 planes) and the
            % stack presents Y-X-Z-T.
            tempFolder = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture);
            filePath = fullfile(tempFolder.Folder, 'stack.mat');
            fileData = reshape(uint16(1:(5*4*6*2)), [5, 4, 6, 2]);
            imagestack.MockVirtualArray.createFile(filePath, size(fileData), "uint16")
            matFile = matfile(filePath, "Writable", true);
            matFile.ImageArray = fileData;

            virtualData = imagestack.MockVirtualArray(filePath, ...
                "DataDimensionArrangement", "YXTZ", ...
                "StackDimensionArrangement", "YXZT");
            stack = imagestack.ImageStack(virtualData);

            timepoint = 5;
            expectedPlanes = permute(fileData(:, :, timepoint, :), [1, 2, 4, 3]);
            testCase.verifyEqual(stack.getFrameSet(timepoint, "extended"), ...
                expectedPlanes)
        end

        function testStandardReadWithPermutedDataOrder(testCase)
            [stack, stackOrderData] = createPermutedStack();
            stack.CurrentPlane = 2;

            testCase.verifyEqual(stack.getFrameSet(4:5), stackOrderData(:, :, 2, 4:5))
        end

        function testExtendedProjectionWithPermutedDataOrder(testCase)
            [stack, stackOrderData] = createPermutedStack();

            projection = stack.getProjection('max', 'all', 'T', 'extended');

            testCase.verifyEqual(projection, max(stackOrderData, [], 4))
        end

        function testChunkDimensionMustBeChannelPlaneOrTime(testCase)
            stack = imagestack.ImageStack(zeros(5, 4, 6, "uint8"), ...
                "DataDimensionArrangement", "YXT");

            testCase.verifyError(@() stack.getChunkSize(40, "Y"), ...
                "IMAGESTACK:InvalidChunkDimension")
        end

        function testGetProjectionRejectsMissingDimension(testCase)
            stack = imagestack.ImageStack(zeros(5, 4, 6, 'uint8'), ...
                'DataDimensionArrangement', 'YXT');

            testCase.verifyError(@() stack.getProjection('max', 'all', 'Z'), ...
                'IMAGESTACK:UnknownDimension')
        end

        function testDownsampleTRejectsStackWithoutTime(testCase)
            singleImage = imagestack.ImageStack(zeros(5, 4, "uint8"), ...
                "DataDimensionArrangement", "YX");
            planeStack = imagestack.ImageStack(zeros(5, 4, 6, "uint8"), ...
                "DataDimensionArrangement", "YXZ");

            testCase.verifyError(@() singleImage.downsampleT(1), ...
                "IMAGESTACK:NoTimeDimension")
            testCase.verifyError(@() planeStack.downsampleT(1), ...
                "IMAGESTACK:NoTimeDimension")
        end
    end
end

function [stack, stackOrderData] = createPermutedStack()
% Backend stores Y-X-T-Z (6 timepoints, 2 planes). The stack presents the
% canonical Y-X-Z-T order, so data order and stack order differ.
backendData = reshape(uint16(1:(5*4*6*2)), [5, 4, 6, 2]);
stack = imagestack.ImageStack(backendData, 'DataDimensionArrangement', 'YXTZ');
stackOrderData = permute(backendData, [1, 2, 4, 3]);
end
