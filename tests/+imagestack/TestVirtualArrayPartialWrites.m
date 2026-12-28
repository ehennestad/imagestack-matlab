classdef TestVirtualArrayPartialWrites < matlab.unittest.TestCase
%TestVirtualArrayPartialWrites Writes that replace part of a frame on disk.
%
%   createArray stores Y-X-C-T data with 2 channels and 3 timepoints.

    properties
        FilePath
    end

    methods (TestMethodSetup)
        function useTemporaryFolder(testCase)
            fixture = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.FilePath = fullfile(fixture.Folder, 'stack.raw');
        end
    end

    methods (Test)
        function testAssignScalarToWholeImages(testCase)
            % The value is a double and the file holds uint16.
            [array, expected] = testCase.createArray();
            cleanup = onCleanup(@() delete(array));

            array(:, :, :, 2) = 7000;

            expected(:, :, :, 2) = 7000;
            testCase.verifyEqual(array(:, :, :, :), expected)

            array(:, :, :, :) = 0;
            testCase.verifyEqual(array(:, :, :, :), zeros(size(expected), 'uint16'))
        end

        function testAssignScalarIsVisibleThroughCache(testCase)
            [array, expected] = testCase.createArray('UseDynamicCache', true);
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :);
            selectedTimepoints = [true, false, true];

            array(:, :, :, selectedTimepoints) = 7000;

            expected(:, :, :, selectedTimepoints) = 7000;
            testCase.verifyEqual(array(:, :, :, :), expected)
        end

        function testWriteOneChannelOfOneTimepoint(testCase)
            [array, expected] = testCase.createArray();
            cleanup = onCleanup(@() delete(array));
            newChannel = 7000 * ones(4, 5, 'uint16');

            array(:, :, 1, 2) = newChannel;

            expected(:, :, 1, 2) = newChannel;
            testCase.verifyEqual(array(:, :, :, :), expected)
        end

        function testWriteChannelsInReversedOrder(testCase)
            % [2 1] selects every channel but is not a whole-frame
            % selection, because the data is assigned in another order.
            [array, expected] = testCase.createArray();
            cleanup = onCleanup(@() delete(array));
            newChannels = cat(3, 7000 * ones(4, 5, "uint16"), 8000 * ones(4, 5, "uint16"));

            array(:, :, [2, 1], 2) = newChannels;

            expected(:, :, [2, 1], 2) = newChannels;
            testCase.verifyEqual(array(:, :, :, :), expected)
        end

        function testWriteImageRegionAcrossTimepoints(testCase)
            [array, expected] = testCase.createArray();
            cleanup = onCleanup(@() delete(array));
            region = 7000 * ones(2, 2, 2, 3, 'uint16');

            array(2:3, 1:2, :, :) = region;

            expected(2:3, 1:2, :, :) = region;
            testCase.verifyEqual(array(:, :, :, :), expected)
        end

        function testPartialWriteIsVisibleThroughCache(testCase)
            [array, expected] = testCase.createArray('UseDynamicCache', true);
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, 1:3);
            newChannel = 7000 * ones(4, 5, 'uint16');

            array(:, :, 2, 1) = newChannel;

            expected(:, :, 2, 1) = newChannel;
            testCase.verifyEqual(array(:, :, :, 1:3), expected)
        end

        function testPartialWriteWithLogicalSubscriptThroughCache(testCase)
            [array, expected] = testCase.createArray("UseDynamicCache", true);
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :);
            mask = logical([0, 1, 1]);
            newChannel = 7000 * ones(4, 5, 1, 2, "uint16");

            array(:, :, 2, mask) = newChannel;

            expected(:, :, 2, mask) = newChannel;
            testCase.verifyEqual(array(:, :, :, :), expected)
        end

        function testWriteFrameSetWritesCurrentChannel(testCase)
            [array, expected] = testCase.createArray();
            delete(array)
            stack = imagestack.ImageStack(testCase.FilePath);
            cleanup = onCleanup(@() delete(stack.Data));
            stack.CurrentChannel = 2;
            newImages = 7000 * ones(4, 5, 1, 2, 'uint16');

            stack.writeFrameSet(newImages, [1, 3])

            expected(:, :, 2, [1, 3]) = newImages;
            testCase.verifyEqual(stack.getFullImage(), expected)
        end

        function testWriteOnePlaneOfOneTimepoint(testCase)
            expected = reshape(uint16(1:(4*5*2*3*2)), [4, 5, 2, 3, 2]);
            array = imagestack.virtual.Binary(testCase.FilePath, size(expected), ...
                "uint16", "DataDimensionArrangement", 'YXCZT');
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :, :) = expected;
            newPlane = 7000 * ones(4, 5, 2, "uint16");

            array(:, :, :, 2, 1) = newPlane;

            expected(:, :, :, 2, 1) = newPlane;
            testCase.verifyEqual(array(:, :, :, :, :), expected)
        end

        function testWriteOneChannelOfFileStoredAsYXTC(testCase)
            % The file stores Y-X-T-C data with 3 timepoints and 2
            % channels. The stack presents Y-X-C-T.
            data = reshape(uint16(1:(4*5*3*2)), [4, 5, 3, 2]);
            expected = permute(data, [1, 2, 4, 3]);
            array = imagestack.virtual.Binary(testCase.FilePath, size(data), ...
                "uint16", "DataDimensionArrangement", 'YXTC');
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :) = expected;
            newChannel = 7000 * ones(4, 5, 1, 2, "uint16");

            array(:, :, 2, [1, 3]) = newChannel;

            expected(:, :, 2, [1, 3]) = newChannel;
            testCase.verifyEqual(array(:, :, :, :), expected)
        end

        function testWriteOutsideSizeIsRejected(testCase)
            [array, expected] = testCase.createArray();
            cleanup = onCleanup(@() delete(array));
            newImages = zeros(4, 5, 2, 'uint16');

            testCase.verifyError(@() writeTimepoint(array, newImages, 4), ...
                'IMAGESTACK:AssignmentOutOfRange')
            testCase.verifyEqual(array(:, :, :, :), expected)
        end
    end

    methods (Access = private)
        function [array, data] = createArray(testCase, varargin)
            data = reshape(uint16(1:(4*5*2*3)), [4, 5, 2, 3]);
            array = imagestack.virtual.Binary(testCase.FilePath, size(data), 'uint16', ...
                'DataDimensionArrangement', 'YXCT', varargin{:});
            array(:, :, :, :) = data;
        end
    end
end

function writeTimepoint(array, images, timepoint)
array(:, :, :, timepoint) = images; %#ok<NASGU>
end
