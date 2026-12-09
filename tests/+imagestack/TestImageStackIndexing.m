classdef TestImageStackIndexing < matlab.unittest.TestCase

    methods (Test)
        function testDirectReadUsesActiveIndexingBackend(testCase)
            data = reshape(uint16(1:5*4*2*3), [5, 4, 2, 3]);
            array = imagestack.data.MatlabArray(data, ...
                DataDimensionArrangement='YXCT', ...
                StackDimensionArrangement='YXTC');

            expected = ipermute(data(:, :, 2, 3), [1, 2, 4, 3]);
            actual = array(:, :, 3, 2);

            testCase.verifyEqual(actual, expected)
        end

        function testDirectWriteUsesActiveIndexingBackend(testCase)
            array = imagestack.data.MatlabArray(zeros(5, 4, 2, 3, 'uint16'), ...
                DataDimensionArrangement='YXCT', ...
                StackDimensionArrangement='YXTC');
            patch = uint16(9 * ones(5, 4));

            array(:, :, 2, 1) = patch;

            testCase.verifyEqual(array.DataArray(:, :, 1, 2), patch)
        end

        function testBaseClassMatchesMatlabRelease(testCase)
            if isMATLABReleaseOlderThan("R2021b")
                expectedSuperclass = "imagestack.data.abstract.ImageStackDataLegacy";
            else
                expectedSuperclass = "imagestack.data.abstract.ImageStackDataModern";
            end

            classInfo = ?imagestack.data.abstract.ImageStackData;
            superclassNames = string({classInfo.SuperclassList.Name});

            testCase.verifyEqual(superclassNames, expectedSuperclass)
        end

        function testGenpathAddsNoIndexingVariant(testCase)
            % Both variants define ImageStackData. If both were on the
            % path, the first would be used without a warning.
            pathEntries = strsplit(genpath(imagestack.toolboxdir()), pathsep);
            pathEntries = pathEntries(~cellfun(@isempty, pathEntries));
            classFiles = fullfile(pathEntries, ...
                '+imagestack', '+data', '+abstract', 'ImageStackData.m');

            testCase.verifyEmpty(classFiles(isfile(classFiles)))
        end

        function testPathHoldsOnlyActiveIndexingVariant(testCase)
            % which(..., "-all") lists only the first ImageStackData on the
            % path, so look for the class file in every path folder.
            pathFolders = string(strsplit(path, pathsep));
            classFiles = fullfile(pathFolders, ...
                "+imagestack", "+data", "+abstract", "ImageStackData.m");
            classFiles = classFiles(isfile(classFiles));
            variantFolder = fullfile("resources", "indexing", ...
                imagestack.internal.indexingVariant());

            testCase.verifyNumElements(classFiles, 1)
            testCase.verifySubstring(classFiles, filesep + variantFolder + filesep)
        end
    end
end
