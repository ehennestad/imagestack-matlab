classdef TestDimensionArrangementPersistence < matlab.unittest.TestCase
%TestDimensionArrangementPersistence Data arrangement of file-backed arrays.
%
%   The data is stored as Y-X-T-Z, which differs from the arrangement that
%   is guessed from a 4D size (Y-X-C-T).

    properties
        FilePath
    end

    properties (Constant)
        DataSize = [5, 4, 3, 2]
        StackOrderPermutation = [1, 2, 4, 3] % Y-X-T-Z data to Y-X-Z-T stack
    end

    methods (TestMethodSetup)
        function useTemporaryFolder(testCase)
            fixture = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.FilePath = fullfile(fixture.Folder, 'stack.raw');
        end
    end

    methods (Test)
        function testCreateWithOnlyDataArrangement(testCase)
            array = testCase.createArray();
            cleanup = onCleanup(@() delete(array));

            testCase.verifyEqual(array.DataDimensionArrangement, 'YXTZ')
            testCase.verifyEqual(array.StackDimensionArrangement, 'YXZT')
            testCase.verifyEqual(size(array), [5, 4, 2, 3])
        end

        function testReopenRestoresSavedArrangement(testCase)
            data = reshape(uint16(1:prod(testCase.DataSize)), testCase.DataSize);
            stackOrderData = permute(data, testCase.StackOrderPermutation);
            array = testCase.createArray();
            array(:, :, :, :) = stackOrderData;
            delete(array)

            reopened = imagestack.virtual.Binary(testCase.FilePath);
            cleanup = onCleanup(@() delete(reopened));

            testCase.verifyEqual(reopened.DataDimensionArrangement, 'YXTZ')
            testCase.verifyEqual(reopened(:, :, :, :), stackOrderData)
        end

        function testReopenKeepsArrangementInMetadataFile(testCase)
            array = testCase.createArray();
            delete(array)

            reopened = imagestack.virtual.Binary(testCase.FilePath);
            delete(reopened)

            testCase.verifyEqual(testCase.readSavedArrangement(), 'YXTZ')
        end

        function testCallerArrangementOverridesSavedArrangement(testCase)
            array = testCase.createArray();
            delete(array)

            reopened = imagestack.virtual.Binary(testCase.FilePath, ...
                'DataDimensionArrangement', 'YXZT');
            delete(reopened)

            testCase.verifyEqual(testCase.readSavedArrangement(), 'YXZT')
        end

        function testReopenAcceptsStackArrangementOfSavedDimensions(testCase)
            array = testCase.createArray();
            delete(array)

            reopened = imagestack.virtual.Binary(testCase.FilePath, ...
                'StackDimensionArrangement', 'YXTZ');
            cleanup = onCleanup(@() delete(reopened));

            testCase.verifyEqual(size(reopened(:, :, :, :)), testCase.DataSize)
        end

        function testReopenRejectsStackArrangementOfOtherDimensions(testCase)
            array = testCase.createArray();
            delete(array)

            testCase.verifyError( ...
                @() imagestack.virtual.Binary(testCase.FilePath, ...
                    'StackDimensionArrangement', 'YXCT'), ...
                'IMAGESTACK:InvalidDimensionArrangement')
            testCase.verifyEqual(testCase.readSavedArrangement(), 'YXTZ')
        end

        function testImageStackReopenRestoresSavedArrangement(testCase)
            array = testCase.createArray();
            delete(array)

            stack = imagestack.ImageStack(testCase.FilePath);
            cleanup = onCleanup(@() delete(stack.Data));

            testCase.verifyEqual(stack.DataDimensionOrder, 'YXTZ')
        end

        function testOpenRestoresSavedArrangement(testCase)
            array = testCase.createArray();
            delete(array)

            reopened = imagestack.open(testCase.FilePath);
            cleanup = onCleanup(@() delete(reopened));

            testCase.verifyEqual(reopened.DataDimensionArrangement, 'YXTZ')
        end

        function testNewFileIgnoresOrphanedMetadataFile(testCase)
            array = testCase.createArray();
            delete(array)
            delete(testCase.FilePath)

            newDataSize = [5, 4, 6];
            array = imagestack.virtual.Binary(testCase.FilePath, newDataSize, "uint16");
            cleanup = onCleanup(@() delete(array));

            testCase.verifyEqual(array.DataDimensionArrangement, 'YXT')
            testCase.verifyEqual(size(array), newDataSize)
        end

        function testCreateFileDoesNotKeepReplacedArrangement(testCase)
            array = testCase.createArray();
            delete(array)

            newDataSize = [5, 4, 6];
            imagestack.virtual.Binary.createFile(testCase.FilePath, newDataSize, 'uint16')
            array = imagestack.virtual.Binary(testCase.FilePath);
            cleanup = onCleanup(@() delete(array));

            testCase.verifyEqual(array.DataDimensionArrangement, 'YXT')
            testCase.verifyEqual(size(array), newDataSize)
        end

        function testRejectedStackArrangementLeavesNoFiles(testCase)
            % The data arrangement guessed for four dimensions is YXCT.
            testCase.verifyError( ...
                @() imagestack.virtual.Binary(testCase.FilePath, ...
                testCase.DataSize, 'uint16', 'StackDimensionArrangement', 'YXZT'), ...
                'IMAGESTACK:InvalidDimensionArrangement')

            testCase.verifyFalse(isfile(testCase.FilePath))
            testCase.verifyFalse(isfile(testCase.getMetadataFilePath()))
        end

        function testReopenWithShorterArrangementIsRejected(testCase)
            array = testCase.createArray();
            delete(array)

            testCase.verifyError( ...
                @() imagestack.virtual.Binary(testCase.FilePath, ...
                "DataDimensionArrangement", 'YXT'), ...
                "IMAGESTACK:InvalidDimensionArrangement")

            % YXTZ is the saved arrangement. The default for data with
            % four dimensions is YXCT.
            reopened = imagestack.virtual.Binary(testCase.FilePath);
            cleanup = onCleanup(@() delete(reopened));
            testCase.verifyEqual(reopened.DataDimensionArrangement, 'YXTZ')
        end

        function testShortSavedArrangementNamesMetadataFile(testCase)
            array = testCase.createArray();
            delete(array)
            testCase.replaceSavedArrangement('YXT')

            try
                imagestack.virtual.Binary(testCase.FilePath);
                testCase.verifyFail("A saved arrangement that is too short must raise an error.")
            catch exception
                testCase.verifyEqual(exception.identifier, ...
                    'IMAGESTACK:InvalidDimensionArrangement')
                testCase.verifySubstring(exception.message, testCase.getMetadataFilePath())
                testCase.verifySubstring(exception.message, 'DataDimensionArrangement')
            end

            % Passing the arrangement once replaces the saved one.
            array = imagestack.virtual.Binary(testCase.FilePath, ...
                "DataDimensionArrangement", 'YXTZ');
            delete(array)
            reopened = imagestack.virtual.Binary(testCase.FilePath);
            cleanup = onCleanup(@() delete(reopened));
            testCase.verifyEqual(reopened.DataDimensionArrangement, 'YXTZ')
        end

        function testShortArrangementNamesFileWithoutDataExtension(testCase)
            array = testCase.createArray();
            delete(array)
            testCase.replaceSavedArrangement('YXT')
            [folder, name] = fileparts(testCase.FilePath);
            sharedPath = fullfile(folder, [name, '.yaml']);
            movefile(testCase.getMetadataFilePath(), sharedPath)

            try
                imagestack.virtual.Binary(testCase.FilePath);
                testCase.verifyFail("A saved arrangement that is too short must raise an error.")
            catch exception
                testCase.verifySubstring(exception.message, sharedPath)
            end
        end

        function testRejectedCreationLeavesNoFiles(testCase)
            testCase.verifyError( ...
                @() imagestack.virtual.Binary(testCase.FilePath, [2, 3, 4, 5], ...
                "uint8", "DataDimensionArrangement", 'YXT'), ...
                "IMAGESTACK:InvalidDimensionArrangement")

            testCase.verifyFalse(isfile(testCase.FilePath))
            testCase.verifyFalse(isfile(testCase.getMetadataFilePath()))
        end

        function testFailedConstructionIsWarningFree(testCase)
            % The destructor runs for an object whose constructor failed.
            % An error in it surfaces as a warning.
            hasConstructionFailed = testCase.verifyWarningFree( ...
                @() testCase.constructWithInvalidOption());

            testCase.verifyTrue(hasConstructionFailed, ...
                "Construction with an invalid stack arrangement must raise an error.")
        end
    end

    methods (Access = private)
        function array = createArray(testCase)
            array = imagestack.virtual.Binary(testCase.FilePath, ...
                testCase.DataSize, 'uint16', 'DataDimensionArrangement', 'YXTZ');
        end

        function arrangement = readSavedArrangement(testCase)
            metadata = jsondecode(fileread(testCase.getMetadataFilePath()));
            arrangement = metadata.DimensionArrangement;
        end

        function replaceSavedArrangement(testCase, arrangement)
            metadata = imagestack.metadata.StackMetadata(testCase.FilePath);
            metadata.DimensionArrangement = arrangement;
            metadata.writeToFile()
        end

        function filePath = getMetadataFilePath(testCase)
            filePath = [testCase.FilePath, '.yaml'];
        end

        function hasConstructionFailed = constructWithInvalidOption(testCase)
            hasConstructionFailed = false;
            try
                imagestack.virtual.Binary(testCase.FilePath, testCase.DataSize, ...
                    'uint16', 'DataDimensionArrangement', 'YXTZ', ...
                    'StackDimensionArrangement', 'YX');
            catch
                % The error is expected. The caller checks that it was
                % raised and that the destructor of the partially built
                % object ran without a warning.
                hasConstructionFailed = true;
            end
        end
    end
end
