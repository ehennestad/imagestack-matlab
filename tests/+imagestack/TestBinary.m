classdef TestBinary < matlab.unittest.TestCase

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
        function testCreateAndReopenBinaryArray(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:60), [5, 4, 3]);

            binaryArray = imagestack.virtual.Binary(filePath, size(data), 'uint16');
            binaryArray(:, :, :) = data;
            clear binaryArray

            reopened = imagestack.virtual.Binary(filePath);
            testCase.verifyEqual(size(reopened), [5, 4, 3])
            testCase.verifyEqual(reopened(:, :, :), data)
        end

        function testNewFileIgnoresMetadataOfDeletedFile(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            array = imagestack.virtual.Binary(filePath, [5, 4, 6], 'uint16');
            array.MetaData.PhysicalSizeX = 0.5;
            array.MetaData.TimeIncrement = 0.1;
            array.MetaData.FrameTimes = 0.1:0.1:0.6;
            delete(array)
            delete(filePath)

            array = imagestack.virtual.Binary(filePath, [3, 3, 2], 'uint16');
            cleanup = onCleanup(@() delete(array));

            defaults = imagestack.metadata.StackMetadata();
            testCase.verifyEqual(array.MetaData.PhysicalSizeX, defaults.PhysicalSizeX)
            testCase.verifyEqual(array.MetaData.TimeIncrement, defaults.TimeIncrement)
            testCase.verifyEmpty(array.MetaData.FrameTimes)
            testCase.verifyEqual(size(array), [3, 3, 2])
        end

        function testImageStackCanOpenBinaryFile(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:60), [5, 4, 3]);

            binaryArray = imagestack.virtual.Binary(filePath, size(data), 'uint16');
            binaryArray(:, :, :) = data;
            clear binaryArray

            stack = imagestack.ImageStack(filePath);
            testCase.verifyEqual(size(stack), [5, 4, 3])
            testCase.verifyEqual(stack.getFrameSet(2), data(:, :, 2))
        end

        function testCreateAndReopenWithStringFilePath(testCase)
            filePath = string(fullfile(testCase.TempFolder, 'stack.raw'));
            data = reshape(uint16(1:60), [5, 4, 3]);

            array = imagestack.virtual.Binary(filePath, size(data), "uint16");
            array(:, :, :) = data;
            delete(array)

            reopened = imagestack.virtual.Binary(filePath);
            cleanup = onCleanup(@() delete(reopened));
            testCase.verifyEqual(reopened(:, :, :), data)
        end

        function testReadFileWithTrailingSizeOfOne(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:(4*5*3)), [4, 5, 3]);
            array = imagestack.virtual.Binary(filePath, [4, 5, 3, 1], ...
                "uint16", "DataDimensionArrangement", 'YXT');
            cleanup = onCleanup(@() delete(array));
            array(:, :, :) = data;

            testCase.verifyEqual(array(:, :, 2), data(:, :, 2))
        end

        function testReadDataPadsMissingSubscripts(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:(4*5*2*3)), [4, 5, 2, 3]);
            array = imagestack.virtual.Binary(filePath, size(data), ...
                "uint16", "DataDimensionArrangement", 'YXCT');
            cleanup = onCleanup(@() delete(array));
            array(:, :, :, :) = data;

            testCase.verifyEqual(array.readData({':', ':'}), data(:, :, 1, 1))
        end

        function testLinearIndexCountsInStackOrder(testCase)
            % Data is stored as T-Y-X. The stack presents Y-X-T.
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:(6*2*3)), [6, 2, 3]);
            stackOrderData = permute(data, [2, 3, 1]);

            binaryArray = imagestack.virtual.Binary(filePath, size(data), "uint16", ...
                "DataDimensionArrangement", 'TYX');
            binaryArray(:, :, :) = stackOrderData;

            for linearIndex = [1, 2, 7, 20, numel(data)]
                testCase.verifyEqual(binaryArray(linearIndex), stackOrderData(linearIndex))
            end
        end

        function testReadingAllElementsWithColonIsRejected(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            array = imagestack.virtual.Binary(filePath, [5, 4, 3], 'uint16');
            cleanup = onCleanup(@() delete(array));

            testCase.verifyError(@() array(:), 'IMAGESTACK:NotImplemented')
        end

        function testIndexListErrorDoesNotSuggestColon(testCase)
            % A file refuses array(:), so the error must not suggest it.
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            array = imagestack.virtual.Binary(filePath, [5, 4, 3], 'uint16');
            cleanup = onCleanup(@() delete(array));

            try
                array([1, 5]);
                testCase.verifyFail("An index list must raise an error.")
            catch exception
                testCase.verifyEqual(exception.identifier, ...
                    'IMAGESTACK:LinearIndexingNotSupported')
                testCase.verifySubstring(exception.message, 'one subscript per dimension (3)')
                testCase.verifyFalse(contains(exception.message, 'colon'))
            end
        end

        function testBinarySupportsDynamicCache(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:120), [5, 4, 6]);

            binaryArray = imagestack.virtual.Binary(filePath, size(data), 'uint16');
            binaryArray(:, :, :) = data;
            clear binaryArray

            binaryArray = imagestack.virtual.Binary(filePath, ...
                'UseDynamicCache', true, 'DynamicCacheSize', 2);
            frameA = binaryArray(:, :, 2);
            frameB = binaryArray(:, :, 2);

            testCase.verifyTrue(binaryArray.HasCachedData)
            testCase.verifyEqual(frameA, data(:, :, 2))
            testCase.verifyEqual(frameB, data(:, :, 2))
        end

        function testWritingKeepsFileSizeAndUpdatesModificationTime(testCase)
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:60), [5, 4, 3]);
            binaryArray = imagestack.virtual.Binary(filePath, size(data), 'uint16');
            delete(binaryArray)
            listingBefore = dir(filePath);
            pause(1.1) % dir gives the modification time in whole seconds

            binaryArray = imagestack.virtual.Binary(filePath);
            binaryArray(:, :, :) = data;
            delete(binaryArray)

            listingAfter = dir(filePath);
            testCase.verifyEqual(listingAfter.bytes, 5*4*3*2)
            testCase.verifyGreaterThan(listingAfter.datenum, listingBefore.datenum)

            reopened = imagestack.virtual.Binary(filePath);
            cleanup = onCleanup(@() delete(reopened));
            testCase.verifyEqual(reopened(:, :, :), data)
        end

        function testClosingKeepsDataOfEveryClass(testCase)
            % Closing a written file rewrites its first element.
            for className = ["uint8", "int16", "uint64", "single", "double"]
                filePath = fullfile(testCase.TempFolder, className + ".raw");
                data = reshape(cast(101:160, className), [5, 4, 3]);
                binaryArray = imagestack.virtual.Binary(char(filePath), size(data), char(className));
                binaryArray(:, :, :) = data;
                delete(binaryArray)

                reopened = imagestack.virtual.Binary(char(filePath));
                testCase.verifyEqual(reopened(:, :, :), data, className)
                delete(reopened)
            end
        end

        function testClosingAfterFolderChangeKeepsOtherFile(testCase)
            % A relative path names another file after the folder changes.
            data = reshape(uint16(1:60), [5, 4, 3]);
            folders = fullfile(testCase.TempFolder, {'first', 'second'});
            for i = 1:2
                mkdir(folders{i})
                binaryArray = imagestack.virtual.Binary( ...
                    fullfile(folders{i}, 'stack.raw'), size(data), 'uint16');
                binaryArray(:, :, :) = data;
                delete(binaryArray)
            end

            originalFolder = cd(folders{1});
            restoreFolder = onCleanup(@() cd(originalFolder));
            binaryArray = imagestack.virtual.Binary('stack.raw');
            binaryArray(:, :, :) = data + 1000;
            cd(folders{2})
            delete(binaryArray)

            testCase.verifyEqual(readElements(fullfile(folders{1}, 'stack.raw')), data(:) + 1000)
            testCase.verifyEqual(readElements(fullfile(folders{2}, 'stack.raw')), data(:))
        end

        function testClosingAfterFolderChangeKeepsOtherMetadata(testCase)
            % Both folders hold a stack.raw with its own metadata file. The
            % first file is opened by a relative path and closed from the
            % second folder.
            folders = fullfile(testCase.TempFolder, {'first', 'second'});
            numTimepoints = [3, 6];
            for i = 1:2
                mkdir(folders{i})
                array = imagestack.virtual.Binary(fullfile(folders{i}, 'stack.raw'), ...
                    [5, 4, numTimepoints(i)], 'uint16', 'DataDimensionArrangement', 'YXT');
                delete(array)
            end

            originalFolder = cd(folders{1});
            restoreFolder = onCleanup(@() cd(originalFolder));
            array = imagestack.virtual.Binary('stack.raw');
            cd(folders{2})
            delete(array)

            for i = 1:2
                array = imagestack.virtual.Binary(fullfile(folders{i}, 'stack.raw'));
                testCase.verifyEqual(size(array), [5, 4, numTimepoints(i)])
                delete(array)
            end
        end

        function testDeletingTransientAfterFolderChangeKeepsOtherFiles(testCase)
            % Both folders hold a stack.raw with its own metadata file. The
            % first file is opened as transient by a relative path and
            % deleted from the second folder.
            folders = fullfile(testCase.TempFolder, {'first', 'second'});
            dataFiles = fullfile(folders, 'stack.raw');
            metadataFiles = cell(1, 2);
            for i = 1:2
                mkdir(folders{i})
                array = imagestack.virtual.Binary(dataFiles{i}, [5, 4, 3], 'uint16');
                metadataFiles{i} = array.MetaData.Filename;
                delete(array)
            end

            originalFolder = cd(folders{1});
            restoreFolder = onCleanup(@() cd(originalFolder));
            array = imagestack.virtual.Binary('stack.raw', 'IsTransient', true);
            cd(folders{2})
            delete(array)

            testCase.verifyTrue(isfile(dataFiles{2}))
            testCase.verifyEqual(isfile(metadataFiles), [false, true])
        end

        function testClosingKeepsFileThatReplacedTheMappedFile(testCase)
            testCase.assumeFalse(ispc, "Windows does not delete a mapped file.")
            filePath = fullfile(testCase.TempFolder, 'stack.raw');
            data = reshape(uint16(1:60), [5, 4, 3]);
            replacedArray = imagestack.virtual.Binary(filePath, size(data), 'uint16');
            replacedArray(:, :, :) = data;

            delete(filePath)
            newArray = imagestack.virtual.Binary(filePath, size(data), 'uint16');
            delete(replacedArray)
            delete(newArray)

            testCase.verifyEqual(readElements(filePath), zeros(60, 1, 'uint16'))
        end
    end
end

function elements = readElements(filePath)
% readElements - Read a file of uint16 values without the class under test
    fileId = fopen(filePath, 'r');
    closeFile = onCleanup(@() fclose(fileId));
    elements = fread(fileId, Inf, '*uint16');
end
