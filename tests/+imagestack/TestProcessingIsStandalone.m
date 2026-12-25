classdef TestProcessingIsStandalone < matlab.unittest.TestCase
%TestProcessingIsStandalone The processing code needs MATLAB only.

    properties (Constant)
        % Namespaces of NANSEN and of the toolboxes it depends on
        FOREIGN_NAMES = ["nansen.", "uiw.", "utility.", "imviewer"]
    end

    methods (Test)
        function testSourceNamesNoOtherToolbox(testCase)
            for filePath = listProcessingFiles()
                source = fileread(filePath);
                for name = testCase.FOREIGN_NAMES
                    testCase.verifyFalse(contains(source, name), ...
                        sprintf('%s contains "%s".', filePath, name))
                end
            end
        end

        function testOnlyMatlabIsRequired(testCase)
            % "toponly" limits the check to the processing files. They call
            % ImageStack, whose requirements are not tested here.
            [~, products] = matlab.codetools.requiredFilesAndProducts( ...
                cellstr(listProcessingFiles()), 'toponly');
            testCase.verifyEqual({products.Name}, {'MATLAB'})
        end
    end
end

function filePaths = listProcessingFiles()
    namespaceFolder = fileparts(which('imagestack.ImageStackProcessor'));
    listing = [ ...
        dir(fullfile(namespaceFolder, 'ImageStackProcessor.m')); ...
        dir(fullfile(namespaceFolder, 'ImageStackIterator.m')); ...
        dir(fullfile(namespaceFolder, '+processing', '**', '*.m'))];
    filePaths = string(fullfile({listing.folder}, {listing.name}));
end
