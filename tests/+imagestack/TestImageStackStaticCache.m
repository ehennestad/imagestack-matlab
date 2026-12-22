classdef TestImageStackStaticCache < matlab.unittest.TestCase
%TestImageStackStaticCache Reads of the static cache through getFrameSet.

    methods (Test)
        function testCacheReadReturnsStoredData(testCase)
            stack = testCase.createVirtualStack([4, 4, 3], "YXT");
            cachedData = 9 * ones(4, 4, 2, "uint8");
            stack.addToStaticCache(cachedData, 1:2)

            testCase.verifyEqual(stack.getFrameSet('cache'), cachedData)
        end

        function testCacheReadSelectsCurrentChannelAndPlane(testCase)
            stack = testCase.createVirtualStack([4, 4, 2, 3, 5], "YXCZT");
            cachedData = reshape(uint8(1:(4*4*2*3*2)), [4, 4, 2, 3, 2]);
            stack.addToStaticCache(cachedData, 1:2)
            stack.CurrentChannel = 2;
            stack.CurrentPlane = 3;

            testCase.verifyEqual(stack.getFrameSet('cache'), cachedData(:, :, 2, 3, :))
            testCase.verifyEqual(stack.getFrameSet('cache', 'extended'), cachedData)
        end

        function testCacheReadWithoutCacheReturnsAllFrames(testCase)
            stack = testCase.createVirtualStack([4, 4, 3], "YXT");

            testCase.verifyFalse(stack.HasStaticCache)
            testCase.verifyEqual(stack.getFrameSet('cache'), stack.getFrameSet('all'))
        end

        function testCacheReadOfInMemoryDataReturnsAllFrames(testCase)
            data = reshape(uint8(1:(4*4*3)), [4, 4, 3]);
            stack = imagestack.ImageStack(data, "DataDimensionArrangement", "YXT");
            stack.addToStaticCache(data(:, :, 1:2), 1:2)

            testCase.verifyEqual(stack.getFrameSet('cache'), data)
            testCase.verifyEqual(stack.getFrameSetSize('cache'), size(data))
        end

        function testGetFrameSetSizeMatchesCacheRead(testCase)
            stack = testCase.createVirtualStack([4, 4, 2, 5], "YXCT");
            testCase.verifyEqual(stack.getFrameSetSize('cache'), [4, 4, 1, 5])

            stack.addToStaticCache(zeros(4, 4, 2, 3, "uint8"), 1:3)

            testCase.verifyEqual(stack.getFrameSetSize("cache"), [4, 4, 1, 3])
            testCase.verifyEqual(stack.getFrameSetSize('cache', 'extended'), [4, 4, 2, 3])
            testCase.verifySize(stack.getFrameSet('cache'), [4, 4, 1, 3])
        end

        function testNewCacheReplacesPreviousCache(testCase)
            stack = testCase.createVirtualStack([4, 4, 3], "YXT");
            stack.addToStaticCache(zeros(4, 4, 2, "uint8"), 1:2)
            replacement = 7 * ones(4, 4, 1, "uint8");

            stack.addToStaticCache(replacement, 3)

            testCase.verifyEqual(stack.getFrameSet('cache'), replacement)
        end

        function testCacheIsNotReadInAnotherDimensionOrder(testCase)
            stack = testCase.createVirtualStack([4, 4, 2, 5], "YXCT");
            stack.addToStaticCache(9 * ones(4, 4, 2, 3, "uint8"), 1:3)

            stack.Data.StackDimensionArrangement = 'YXTC';

            testCase.verifyFalse(stack.HasStaticCache)
            testCase.verifyEqual(stack.getFrameSet('cache'), stack.getFrameSet('all'))
            testCase.verifyEqual(stack.getFrameSetSize('cache'), [4, 4, 5])
        end

        function testEmptyDataClearsCache(testCase)
            stack = testCase.createVirtualStack([4, 4, 3], "YXT");
            stack.addToStaticCache(9 * ones(4, 4, 2, "uint8"), 1:2)

            stack.addToStaticCache([])

            testCase.verifyFalse(stack.HasStaticCache)
            testCase.verifyEqual(stack.getCacheByteSize(), 0)
            testCase.verifyEqual(stack.getFrameSet('cache'), stack.getFrameSet('all'))
        end

        function testCacheMustHoldEveryChannel(testCase)
            stack = testCase.createVirtualStack([4, 4, 2, 3], "YXCT");
            currentChannelData = stack.getFrameSet(1:2);

            testCase.verifyError( ...
                @() stack.addToStaticCache(currentChannelData, 1:2), ...
                'IMAGESTACK:InvalidCacheSize')
            testCase.verifyFalse(stack.HasStaticCache)
        end
    end

    methods (Access = private)
        function stack = createVirtualStack(testCase, dataSize, arrangement)
        %createVirtualStack Stack on a file of zeros.
            fixture = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture);
            filePath = fullfile(fixture.Folder, 'stack.raw');
            fileData = imagestack.virtual.Binary(filePath, dataSize, 'uint8', ...
                'DataDimensionArrangement', char(arrangement), ...
                'StackDimensionArrangement', char(arrangement));
            testCase.addTeardown(@() delete(fileData))
            stack = imagestack.ImageStack(fileData);
        end
    end
end
