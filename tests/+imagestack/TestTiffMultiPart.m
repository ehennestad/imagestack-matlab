classdef TestTiffMultiPart < matlab.unittest.TestCase

    properties
        TempFolder
    end

    methods (TestMethodSetup)
        function createTempFolder(testCase)
            testCase.TempFolder = tempname;
            mkdir(testCase.TempFolder)
        end
    end

    methods (TestMethodTeardown)
        function removeTempFolder(testCase)
            if isfolder(testCase.TempFolder)
                rmdir(testCase.TempFolder, 's')
            end
        end
    end

    methods (Test)
        function testOpenSingleMultipageTiff(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.tif');
            data = reshape(uint16(1:60), [5, 4, 3]);
            writeMultipageTiff(filePath, data)

            array = imagestack.virtual.TiffMultiPart(filePath);

            testCase.verifyEqual(size(array), [5, 4, 3])
            testCase.verifyEqual(array(:, :, :), data)
        end

        function testOpenMultipartTiffStack(testCase)
            filePath1 = fullfile(testCase.TempFolder, 'stack_001.tif');
            filePath2 = fullfile(testCase.TempFolder, 'stack_002.tif');

            data1 = reshape(uint16(1:40), [5, 4, 2]);
            data2 = reshape(uint16(41:80), [5, 4, 2]);
            writeMultipageTiff(filePath1, data1)
            writeMultipageTiff(filePath2, data2)

            array = imagestack.virtual.TiffMultiPart(filePath1);

            expected = cat(3, data1, data2);
            testCase.verifyEqual(size(array), [5, 4, 4])
            testCase.verifyEqual(array(:, :, :), expected)
        end

        function testOpenSingleTiffWithStringFilePath(testCase)
            filePath = string(fullfile(testCase.TempFolder, 'stack.tif'));
            data = reshape(uint16(1:60), [5, 4, 3]);
            writeMultipageTiff(filePath, data)

            array = imagestack.virtual.TiffMultiPart(filePath);
            opened = imagestack.open(filePath);

            testCase.verifyEqual(array.FilePath, char(filePath))
            testCase.verifyEqual(array(:, :, :), data)
            testCase.verifyClass(opened, 'imagestack.virtual.TiffMultiPart')
            testCase.verifyEqual(opened(:, :, :), data)
        end

        function testOpenMultipartTiffStackWithStrings(testCase)
            filePaths = fullfile(testCase.TempFolder, ["stack_001.tif", "stack_002.tif"]);
            data = reshape(uint16(1:80), [5, 4, 4]);
            writeMultipageTiff(filePaths(1), data(:, :, 1:2))
            writeMultipageTiff(filePaths(2), data(:, :, 3:4))

            foundFromFirstFile = imagestack.virtual.TiffMultiPart(filePaths(1));
            listedInReverse = imagestack.virtual.TiffMultiPart(filePaths([2, 1]));

            testCase.verifyEqual(foundFromFirstFile(:, :, :), data)
            testCase.verifyEqual(listedInReverse(:, :, :), data(:, :, [3, 4, 1, 2]))
        end

        function testCallerArrangementIsUsed(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.tif');
            data = reshape(uint16(1:80), [5, 4, 4]);
            writeMultipageTiff(filePath, data)

            stack = imagestack.ImageStack(filePath, ...
                'DataDimensionArrangement', 'YXZ');

            testCase.verifyEqual(stack.Data.DataDimensionArrangement, 'YXZ')
            testCase.verifyEqual([stack.NumPlanes, stack.NumTimepoints], [4, 1])
            testCase.verifyEqual(stack.Data(:, :, 3), data(:, :, 3))
        end

        function testCallerArrangementIsUsedForColorFile(testCase)
            filePath = fullfile(testCase.TempFolder, 'color.tif');
            data = reshape(uint8(1:(5*4*3*2)), [5, 4, 3, 2]);
            imwrite(data(:, :, :, 1), filePath, 'tif')
            imwrite(data(:, :, :, 2), filePath, 'tif', 'WriteMode', 'append')

            array = imagestack.virtual.TiffMultiPart(filePath, ...
                'DataDimensionArrangement', 'YXCZ');

            testCase.verifyEqual(array.DataDimensionArrangement, 'YXCZ')
            testCase.verifyEqual(array(:, :, :, 2), data(:, :, :, 2))
        end

        function testUnsupportedArrangementIsRejected(testCase)
            grayscalePath = fullfile(testCase.TempFolder, 'stack.tif');
            writeMultipageTiff(grayscalePath, reshape(uint16(1:60), [5, 4, 3]))
            colorFolder = fullfile(testCase.TempFolder, 'color');
            mkdir(colorFolder)
            colorPath = fullfile(colorFolder, 'color.tif');
            imwrite(reshape(uint8(1:60), [5, 4, 3]), colorPath, 'tif')

            for arrangement = {'TYX', 'YXCT'}
                testCase.verifyError( ...
                    @() imagestack.virtual.TiffMultiPart(grayscalePath, ...
                    'DataDimensionArrangement', arrangement{1}), ...
                    'IMAGESTACK:InvalidDimensionArrangement')
            end
            testCase.verifyError( ...
                @() imagestack.virtual.TiffMultiPart(colorPath, ...
                'DataDimensionArrangement', 'YXT'), ...
                'IMAGESTACK:InvalidDimensionArrangement')
        end

        function testReadWithLogicalFrameSubscript(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.tif');
            data = reshape(uint16(1:60), [5, 4, 3]);
            writeMultipageTiff(filePath, data)
            array = imagestack.virtual.TiffMultiPart(filePath);

            testCase.verifyEqual(array(:, :, [true, false, true]), data(:, :, [1, 3]))
        end

        function testReadAfterFolderChange(testCase)
            data = reshape(uint16(1:60), [5, 4, 3]);
            writeMultipageTiff(fullfile(testCase.TempFolder, 'stack.tif'), data)
            otherFolder = fullfile(testCase.TempFolder, 'other');
            mkdir(otherFolder)

            originalFolder = cd(testCase.TempFolder);
            restoreFolder = onCleanup(@() cd(originalFolder));
            relativePaths = {'stack.tif', {'stack.tif'}};
            for i = 1:numel(relativePaths)
                cd(testCase.TempFolder)
                array = imagestack.virtual.TiffMultiPart(relativePaths{i});
                cd(otherFolder)
                testCase.verifyEqual(array(:, :, 2), data(:, :, 2))
            end
        end

        function testImageStackCanOpenTiff(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.tif');
            data = reshape(uint16(1:60), [5, 4, 3]);
            writeMultipageTiff(filePath, data)

            stack = imagestack.ImageStack(filePath);

            testCase.verifyEqual(size(stack), [5, 4, 3])
            testCase.verifyEqual(stack.getFrameSet(2), data(:, :, 2))
        end

        function testWriteIsRejected(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.tif');
            data = reshape(uint16(1:60), [5, 4, 3]);
            writeMultipageTiff(filePath, data)
            array = imagestack.virtual.TiffMultiPart(filePath);

            testCase.verifyError(@() writeFirstImage(array), 'IMAGESTACK:ReadOnly')
        end
    end
end

function writeMultipageTiff(filePath, data)
for i = 1:size(data, 3)
    if i == 1
        imwrite(data(:, :, i), filePath, 'tif')
    else
        imwrite(data(:, :, i), filePath, 'tif', 'WriteMode', 'append')
    end
end
end

function writeFirstImage(array)
array(:, :, 1) = zeros(5, 4, 'uint16');
end
