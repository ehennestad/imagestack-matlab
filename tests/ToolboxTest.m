classdef ToolboxTest <  matlab.unittest.TestCase
% ToolboxTest - Unit test for testing the toolbox functions.


    methods (Test)
        function testToolboxDir(testCase)
            pathStr = imagestack.toolboxdir();
            testCase.verifyClass(pathStr, 'char')
            testCase.verifyTrue(isfolder(pathStr))
            testCase.verifyTrue(isfile(fullfile(pathStr, 'Contents.m')))
            testCase.verifyTrue(isfolder(fullfile(pathStr, '+imagestack')))
        end

        function testGettingStartedFindsExamplesFolder(testCase)
            output = evalc('gettingStarted()');
            testCase.verifySubstring(output, imagestack.toolboxdir())
            testCase.verifyFalse(contains(output, 'not found'))
        end

        function testToolboxVersion(testCase)
            versionStr = imagestack.toolboxversion();
            testCase.verifyClass(versionStr, 'char')
            testCase.verifyTrue(startsWith(versionStr, 'Version'))
        end
    end
end
