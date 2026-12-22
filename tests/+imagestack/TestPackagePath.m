classdef TestPackagePath < matlab.unittest.TestCase
%TestPackagePath Tests the path of the packaged toolbox.

    methods (TestClassSetup)
        function addToolsToPath(testCase)
            projectFolder = fileparts(fileparts(fileparts(mfilename("fullpath"))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(projectFolder, "tools")))
        end
    end

    methods (Test)
        function testPathHoldsOnlyModernVariant(testCase)
            pathFolders = imagestacktools.listPackagePathFolders();

            classFiles = fullfile(pathFolders, ...
                "+imagestack", "+data", "+abstract", "ImageStackData.m");
            [~, variantNames] = fileparts(pathFolders(isfile(classFiles)));

            testCase.verifyEqual(variantNames, "modern")
        end

        function testMinimumReleaseSupportsModernVariant(testCase)
            toolboxInfoFile = fullfile( ...
                imagestacktools.projectdir(), "tools", "MLToolboxInfo.json");
            toolboxInfo = jsondecode(fileread(toolboxInfoFile));

            testCase.verifyEqual( ...
                toolboxInfo.ToolboxOptions.MinimumMatlabRelease, 'R2021b')
        end
    end
end
