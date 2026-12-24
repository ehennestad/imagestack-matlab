classdef TestDynamicFrameCache < matlab.unittest.TestCase
%TestDynamicFrameCache Reads through the dynamic frame cache of a VirtualArray.

    properties
        Folder
    end

    methods (TestMethodSetup)
        function useTemporaryFolder(testCase)
            fixture = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = fixture.Folder;
        end
    end

    methods (Test)
        function testCachedFramesReturnInRequestedOrder(testCase)
            [array, data] = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));

            % Fill the cache in an order that differs from the frame order.
            array(:, :, 3);
            array(:, :, 1:2);

            testCase.verifyEqual(array(:, :, 1:3), data(:, :, 1:3))
            testCase.verifyEqual(array(:, :, [3, 1]), data(:, :, [3, 1]))
        end

        function testRepeatedFrameIndexReturnsRepeatedFrames(testCase)
            [array, data] = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));

            % Frame 2 is cached before it is requested twice.
            array(:, :, 2);

            testCase.verifyEqual(array(:, :, [2, 2]), data(:, :, [2, 2]))
            testCase.verifyEqual(array(:, :, [2, 5, 2]), data(:, :, [2, 5, 2]))
        end

        function testWriteInvalidatesCachedFrame(testCase)
            [array, data] = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));
            array(:, :, 1:2);
            newImage = 9000 * ones(4, 5, 'uint16');

            array(:, :, 1) = newImage;

            testCase.verifyEqual(array(:, :, 1), newImage)
            testCase.verifyEqual(array(:, :, 2), data(:, :, 2))
        end

        function testLogicalFrameSubscriptReadsSelectedFrames(testCase)
            [array, data] = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));
            mask = logical([1, 0, 1, 0, 0, 0]);

            testCase.verifyEqual(array(:, :, mask), data(:, :, mask), ...
                "Read with an empty cache.")

            array(:, :, :);
            testCase.verifyEqual(array(:, :, mask), data(:, :, mask), ...
                "Read with a full cache.")
        end

        function testWriteWithLogicalFrameSubscriptInvalidatesCache(testCase)
            [array, data] = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));
            array(:, :, :);
            mask = logical([1, 0, 1, 0, 0, 0]);
            newImages = 9000 + reshape(uint16(1:(4*5*2)), [4, 5, 2]);

            array(:, :, mask) = newImages;

            expectedData = data;
            expectedData(:, :, mask) = newImages;
            testCase.verifyEqual(array(:, :, :), expectedData)
        end

        function testFrameIndexZeroIsRejected(testCase)
            % An empty cache slot must not match index 0.
            [array, ~] = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));

            testCase.verifyError(@() array(:, :, 0), 'MATLAB:badsubscript', ...
                "Read with an empty cache.")

            array(:, :, :);
            array(:, :, 2) = 9000 * ones(4, 5, 'uint16');
            testCase.verifyError(@() array(:, :, 0), 'MATLAB:badsubscript', ...
                "Read after a write to a cached frame.")
        end

        function testCacheRangeSpansCachedFrames(testCase)
            cache = imagestack.utility.FrameCache([4, 5, 6], 'uint16', 1000);
            testCase.verifyEqual(cache.CacheRange, [0, 0])

            cache.submitData(zeros(4, 5, 3, 'uint16'), [2, 3, 5])
            cache.invalidateData(5)

            testCase.verifyEqual(cache.CacheRange, [2, 3])
        end

        function testCacheSmallerThanRequest(testCase)
            [array, data] = testCase.createCachedArray('DynamicCacheSize', 2);
            cleanup = onCleanup(@() delete(array));

            for repeat = 1:3
                testCase.verifyEqual(array(:, :, 1:5), data(:, :, 1:5))
                testCase.verifyEqual(array(:, :, [6, 1, 4]), data(:, :, [6, 1, 4]))
            end
        end

        function testChangingArrangementRebuildsCache(testCase)
            data = reshape(uint16(1:(4*5*2*3)), [4, 5, 2, 3]);
            filePath = fullfile(testCase.Folder, 'rearranged.raw');
            array = imagestack.virtual.Binary(filePath, size(data), 'uint16', ...
                'DataDimensionArrangement', 'YXCT', 'UseDynamicCache', true);
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :) = data;
            array(:, :, :, 1:2);

            % The frame dimension moves from 4 to 3.
            array.DataDimensionArrangement = 'YXTC';

            reference = imagestack.data.MatlabArray(data, DataDimensionArrangement='YXTC');
            testCase.verifyEqual(array(:, :, :, :), reference(:, :, :, :))
        end

        function testAssigningUseDynamicCacheTurnsCacheOnAndOff(testCase)
            [array, data] = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));

            array.UseDynamicCache = false;
            testCase.verifyFalse(array.HasCachedData)
            testCase.verifyEqual(array(:, :, 2), data(:, :, 2))

            array.UseDynamicCache = true;
            testCase.verifyTrue(array.HasCachedData)
            testCase.verifyEqual(array(:, :, 2), data(:, :, 2), "Read with an empty cache.")
            testCase.verifyEqual(array(:, :, 2), data(:, :, 2), "Read from the cache.")
        end

        function testDisabledCacheIsNotReadAfterArrangementChange(testCase)
            % Channels and timepoints swap places in the file, so data that
            % was cached in the first arrangement is wrong in the second.
            data = reshape(uint16(1:(4*5*2*3)), [4, 5, 2, 3]);
            filePath = fullfile(testCase.Folder, 'disabledCache.raw');
            array = imagestack.virtual.Binary(filePath, size(data), "uint16", ...
                "DataDimensionArrangement", 'YXCT', "UseDynamicCache", true);
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :) = data;
            array(:, :, :, 1:2);

            array.UseDynamicCache = false;
            array.DataDimensionArrangement = 'YXTC';

            reference = imagestack.data.MatlabArray(data, DataDimensionArrangement='YXTC');
            testCase.verifyEqual(array(:, :, :, :), reference(:, :, :, :))
        end

        function testUseDynamicCacheMustBeScalar(testCase)
            array = testCase.createCachedArray();
            cleanup = onCleanup(@() delete(array));

            % Without the scalar size, 'off' is converted to three true values.
            testCase.verifyError(@() setfield(array, 'UseDynamicCache', 'off'), ...
                'MATLAB:validation:IncompatibleSize')
            testCase.verifyTrue(array.UseDynamicCache)
        end

        function testAssigningCurrentUseDynamicCacheKeepsCache(testCase)
            array = testCase.createCachedArrayOfClass(@imagestack.BinaryReadSpy);
            cleanup = onCleanup(@() delete(array));
            array(:, :, 1:3);
            array.clearRecord()

            array.UseDynamicCache = true;

            array(:, :, 1:3);
            testCase.verifyEmpty(array.FrameIndicesRead, ...
                "The three cached images must not be read from the file again.")
        end

        function testAssigningDynamicCacheSizeResizesCache(testCase)
            [array, data] = testCase.createCachedArrayOfClass( ...
                @imagestack.BinaryReadSpy, 'DynamicCacheSize', 2);
            cleanup = onCleanup(@() delete(array));
            array(:, :, 1:2);

            array.DynamicCacheSize = 6;
            array(:, :, 1:6);
            array.clearRecord()
            testCase.verifyEqual(array(:, :, 1:6), data)
            testCase.verifyEmpty(array.FrameIndicesRead, ...
                "The enlarged cache must hold all six images.")

            array.DynamicCacheSize = 1;
            array(:, :, 1:6);
            array.clearRecord()
            testCase.verifyEqual(array(:, :, 1:6), data)
            testCase.verifyNumElements(array.FrameIndicesRead, 5, ...
                "The reduced cache must hold one image.")
        end

        function testDynamicCacheSizeAssignedWhileCacheIsOff(testCase)
            array = testCase.createCachedArray('DynamicCacheSize', 2);
            cleanup = onCleanup(@() delete(array));
            array.UseDynamicCache = false;

            array.DynamicCacheSize = 6;
            testCase.verifyFalse(array.HasCachedData)
        end

        function testFailedCacheResizeKeepsDynamicCacheSize(testCase)
            filePath = fullfile(testCase.Folder, 'oversized.raw');
            array = imagestack.OversizedVirtualArray(filePath, ...
                'UseDynamicCache', true, 'DynamicCacheSize', 3);
            cleanup = onCleanup(@() delete(array));

            testCase.verifyError(@() setfield(array, 'DynamicCacheSize', 1e11), ...
                'MATLAB:pmaxsize')
            testCase.verifyEqual(array.DynamicCacheSize, 3)
        end

        function testAssigningCurrentDynamicCacheSizeKeepsCache(testCase)
            array = testCase.createCachedArrayOfClass( ...
                @imagestack.BinaryReadSpy, 'DynamicCacheSize', 6);
            cleanup = onCleanup(@() delete(array));
            array(:, :, 1:6);
            array.clearRecord()

            array.DynamicCacheSize = array.DynamicCacheSize;

            array(:, :, 1:6);
            testCase.verifyEmpty(array.FrameIndicesRead, ...
                "The six cached images must not be read from the file again.")
        end

        function testCacheLengthFollowsLeadingDimension(testCase)
            numFrames = 6;
            cache = imagestack.utility.FrameCache([4, 5, numFrames, 2], 'uint16', 1000, ...
                'LeadingDimension', 3);

            testCase.verifyEqual(cache.CacheLength, numFrames)
        end

        function testFrameDimensionOfLengthOne(testCase)
            % MATLAB drops trailing dimensions of length 1, so the cache
            % array has fewer dimensions than the frame dimension number.
            data = reshape(uint16(1:(4*5)), [4, 5]);
            filePath = fullfile(testCase.Folder, 'singleTimepoint.raw');
            array = imagestack.virtual.Binary(filePath, [4, 5, 1, 1], "uint16", ...
                "DataDimensionArrangement", 'YXCT', "UseDynamicCache", true);
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :) = data;

            testCase.verifyEqual(array(:, :, :, 1), data, "Read with an empty cache.")
            testCase.verifyEqual(array(:, :, :, 1), data, "Read from the cache.")
        end

        function testLeadingDimensionBeyondDataSize(testCase)
            image = reshape(uint16(1:(4*5)), [4, 5]);
            cache = imagestack.utility.FrameCache([4, 5], "uint16", 1000, ...
                "LeadingDimension", 4);

            cache.submitData(image, 1)

            testCase.verifyEqual(cache.CacheLength, 1)
            testCase.verifyEqual(cache.fetchData(1), image)
        end
    end

    methods (Access = private)
        function [array, data] = createCachedArray(testCase, varargin)
            [array, data] = testCase.createCachedArrayOfClass( ...
                @imagestack.virtual.Binary, varargin{:});
        end

        function [array, data] = createCachedArrayOfClass(testCase, constructor, varargin)
            data = reshape(uint16(1:(4*5*6)), [4, 5, 6]);
            filePath = fullfile(testCase.Folder, 'cached.raw');
            array = constructor(filePath, size(data), 'uint16', ...
                'DataDimensionArrangement', 'YXT', 'UseDynamicCache', true, varargin{:});
            array(:, :, :) = data;
        end
    end
end
