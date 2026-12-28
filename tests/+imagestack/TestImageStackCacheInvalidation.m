classdef TestImageStackCacheInvalidation < matlab.unittest.TestCase
%TestImageStackCacheInvalidation Derived caches follow changes to Data.

    methods (Test)
        function testReplacingDataClearsProjectionAndLimits(testCase)
            stack = createStack(1);
            stack.getFullProjection('max');
            stack.getDataIntensityLimits();

            stack.Data = createBackend(200);

            testCase.verifyEqual(stack.getFullProjection('max'), 200 * ones(4, 4, 'uint8'))
            testCase.verifyEqual(stack.getDataIntensityLimits(), [200, 200])
        end

        function testFullProjectionFollowsStackDimensionOrder(testCase)
            data = reshape(uint8(1:(4*6*3)), [4, 6, 3]);
            stack = imagestack.ImageStack(data, 'DataDimensionArrangement', 'YXT');
            expected = max(data, [], 3);
            testCase.verifyEqual(stack.getFullProjection('max'), expected)

            stack.Data.StackDimensionArrangement = 'XYT';

            testCase.verifyEqual(stack.getFullProjection('max'), expected')
        end

        function testIndexedWriteThroughDataClearsDerivedCaches(testCase)
            stack = createStack(1);
            stack.getFullProjection('max');
            stack.getDataIntensityLimits();
            stack.addToStaticCache(stack.getFrameSet(1:2), 1:2)

            stack.Data(:, :, 1) = 200 * ones(4, 4, 'uint8');

            testCase.verifyEqual(stack.getFullProjection('max'), 200 * ones(4, 4, 'uint8'))
            testCase.verifyEqual(stack.getDataIntensityLimits(), [1, 200])
            testCase.verifyFalse(stack.HasStaticCache)
        end

        function testAssignedLimitsAreKeptWhenDataChanges(testCase)
            stack = createStack(1);
            stack.DataIntensityLimits = [0, 50];

            stack.Data(:, :, 1) = 200 * ones(4, 4, "uint8");
            testCase.verifyEqual(stack.getDataIntensityLimits(), [0, 50])

            stack.writeFrameSet(200 * ones(4, 4, "uint8"), 2)
            testCase.verifyEqual(stack.getDataIntensityLimits(), [0, 50])

            stack.insertImage(200 * ones(4, 4, "uint8"), 1)
            testCase.verifyEqual(stack.getDataIntensityLimits(), [0, 50])

            % Without an assigned value the limits follow the data again.
            stack.DataIntensityLimits = [];
            testCase.verifyEqual(stack.getDataIntensityLimits(), [1, 200])
        end

        function testComputedLimitsAreReadableAsProperty(testCase)
            stack = createStack(1);
            testCase.verifyEmpty(stack.DataIntensityLimits)

            stack.getDataIntensityLimits();

            testCase.verifyEqual(stack.DataIntensityLimits, [1, 1])
        end

        function testReplacingDataClearsStaticCache(testCase)
            stack = createStack(1);
            stack.addToStaticCache(stack.getFrameSet(1:2), 1:2)
            testCase.assertTrue(stack.HasStaticCache)

            stack.Data = createBackend(200);

            testCase.verifyFalse(stack.HasStaticCache)
        end

        function testWriteFrameSetClearsStaticCache(testCase)
            stack = createStack(1);
            stack.addToStaticCache(stack.getFrameSet(1:2), 1:2)

            stack.writeFrameSet(200 * ones(4, 4, 'uint8'), 1)

            testCase.verifyFalse(stack.HasStaticCache)
        end

        function testInsertImageClearsStaticCache(testCase)
            stack = createStack(1);
            stack.addToStaticCache(stack.getFrameSet(1:2), 1:2)

            stack.insertImage(200 * ones(4, 4, "uint8"), 1)

            testCase.verifyFalse(stack.HasStaticCache)
        end

        function testDataRejectsValueThatIsNotABackend(testCase)
            stack = createStack(1);

            testCase.verifyError(@() assignData(stack, ones(4, 4, 3)), ...
                'IMAGESTACK:InvalidData')
        end
    end
end

function stack = createStack(fillValue)
stack = imagestack.ImageStack(createBackend(fillValue));
end

function backend = createBackend(fillValue)
data = fillValue * ones(4, 4, 3, 'uint8');
backend = imagestack.data.MatlabArray(data, DataDimensionArrangement='YXT');
end

function assignData(stack, value)
stack.Data = value;
end
