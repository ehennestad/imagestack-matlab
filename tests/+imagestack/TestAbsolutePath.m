classdef TestAbsolutePath < matlab.unittest.TestCase
%TestAbsolutePath Conversion of relative paths by imagestack.utility.absolutePath.

    properties
        Folder  % Current folder of the test, as pwd reports it
    end

    methods (TestMethodSetup)
        function useTemporaryFolder(testCase)
            testCase.applyFixture( ...
                matlab.unittest.fixtures.WorkingFolderFixture);
            testCase.Folder = pwd;
            mkdir('data')
            fclose(fopen(fullfile('data', 'stack.raw'), 'w'));
        end
    end

    methods (Test)
        function testRelativePathsAreMadeAbsolute(testCase)
            for relativePath = string({'data', fullfile('data', 'stack.raw')})
                testCase.verifyEqual(imagestack.utility.absolutePath(relativePath), ...
                    fullfile(testCase.Folder, char(relativePath)))
            end
        end

        function testAbsolutePathIsUnchanged(testCase)
            filePath = fullfile(testCase.Folder, 'data', 'stack.raw');

            testCase.verifyEqual(imagestack.utility.absolutePath(filePath), filePath)
        end

        function testAbsolutePathIsNotLookedUpBelowCurrentFolder(testCase)
            % A copy of the folder tree below the current folder, as in a
            % backup, must not be used in place of the given path.
            filePath = fullfile(testCase.Folder, 'data', 'stack.raw');
            testCase.assumeFalse(ispc, "A drive letter cannot be part of a folder name.")
            mkdir(fullfile(testCase.Folder, fileparts(filePath)))
            copyfile(filePath, fullfile(testCase.Folder, filePath))

            testCase.verifyEqual(imagestack.utility.absolutePath(filePath), filePath)
        end

        function testNameOutsideCurrentFolderIsUnchanged(testCase)
            testCase.verifyEqual(imagestack.utility.absolutePath("missing.tif"), 'missing.tif')
        end
    end
end
