classdef TestImageStackProcessorProvenance < matlab.unittest.TestCase
%TestImageStackProcessorProvenance Documents that describe a run.

    properties
        Folder
        SourcePath
        TargetPath
        Stack
    end

    methods (TestMethodSetup)
        function createSource(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(fixture.Folder);
            testCase.SourcePath = fullfile(testCase.Folder, "source.raw");
            testCase.TargetPath = fullfile(testCase.Folder, "target.raw");
            testCase.Stack = imagestack.ProcessorTestHelpers.createStack('YXCZT', ...
                FilePath=testCase.SourcePath);
            % A Binary writes its metadata file when it is deleted, which
            % needs the folder. Teardown runs before the folder is removed.
            testCase.addTeardown(@() testCase.closeSource())
        end
    end

    methods (Test)
        function testDocumentDescribesTheRun(testCase)
            processor = testCase.createProcessor(Gain=3);
            processor.run()

            document = imagestack.processing.readProvenance(testCase.TargetPath);

            testCase.verifyEqual(document.Format, 'imagestack.processing.provenance')
            testCase.verifyEqual(document.FormatVersion, 1)
            testCase.verifyEqual(document.RunId, processor.getRunRecord().RunId)
            testCase.verifyMatches(document.RunId, '^\d{8}T\d{6}Z-[0-9a-f]{4}$')
            testCase.verifyEqual(document.Status, 'complete')
            testCase.verifyEqual(document.ResultName, 'ScalingProcessor')
            testCase.verifyEqual(document.Processor, struct( ...
                'Class', 'imagestack.ScalingProcessor', 'Version', '1', 'MethodName', 'Scale images'))
            testCase.verifyEqual(document.Options, struct('Gain', 3))
            testCase.verifyEqual(document.Layout.ChunkLength, 4)
            testCase.verifyEqual(document.Layout.NumParts, 3)
            testCase.verifyEqual(document.Layout.TimepointInterval, [1; 11])
            testCase.verifyEqual(document.Progress.NumCompleted, 3)

            testCase.verifyEqual(document.Source.BackendClass, 'imagestack.virtual.Binary')
            testCase.verifyTrue(endsWith(document.Source.FilePath, "source.raw"))
            testCase.verifyEqual(document.Source.FileBytes, 5*7*2*3*11*2)
            testCase.verifyMatches(document.Source.FileModified, '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$')
            testCase.verifyEqual(document.Source.Size', [5, 7, 2, 3, 11])
            testCase.verifyNumElements(document.Source.ContentSample, 3)
            testCase.verifyTrue(endsWith(document.Target.FilePath, "target.raw"))
            testCase.verifyEqual(document.Target.DataType, 'uint16')
            testCase.verifyEqual(document.Target.Size', [5, 7, 2, 3, 11])
        end

        function testStoreHoldsTheSameDocument(testCase)
            processor = testCase.createProcessor();
            processor.run()

            storePath = fullfile(testCase.Folder, "results", "ScalingProcessorProvenance.json");
            testCase.verifyEqual(fileread(storePath), ...
                fileread(testCase.TargetPath + ".provenance.json"))
        end

        function testSessionsOfAFailedAndAResumedRun(testCase)
            first = testCase.createProcessor(FailAtPart=2);
            testCase.verifyError(@() first.run(), 'TEST:PartFailed')
            document = imagestack.processing.readProvenance(testCase.TargetPath);
            testCase.verifyEqual(document.Status, 'incomplete')
            testCase.verifyEqual(document.Finished, '')
            testCase.verifyEqual(document.Progress.NumCompleted, 1)
            clear first

            second = testCase.createProcessor();
            second.run()

            document = imagestack.processing.readProvenance(testCase.TargetPath);
            testCase.verifyEqual(document.Status, 'complete')
            testCase.verifyEqual({document.Sessions.Outcome}, {'failed', 'complete'})
            testCase.verifyEqual([document.Sessions.PartsProcessed], [1, 2])
            testCase.verifyEqual(document.Sessions(1).ErrorIdentifier, 'TEST:PartFailed')
            testCase.verifyEqual(document.Sessions(1).ErrorMessage, 'Part 2 failed.')
            testCase.verifyEqual(document.Sessions(2).MatlabRelease, ['R', version('-release')])
            testCase.verifyEqual(document.Sessions(2).Platform, computer('arch'))
        end

        function testTargetIsMarkedIncompleteWhileItIsWritten(testCase)
            % MessageFcn runs during the run, before each part.
            statuses = containers.Map('KeyType', 'double', 'ValueType', 'char');
            processor = testCase.createProcessor(MessageFcn=@(message) ...
                recordStatus(statuses, message, testCase.TargetPath));
            processor.run()

            testCase.verifyEqual(values(statuses), {'incomplete', 'incomplete', 'incomplete'})
        end

        function testPartialSession(testCase)
            processor = testCase.createProcessor();
            processor.run(PartsToProcess=1)
            document = imagestack.processing.readProvenance(testCase.TargetPath);
            testCase.verifyEqual(document.Status, 'incomplete')
            testCase.verifyEqual(document.Sessions.Outcome, 'partial')
        end

        function testCrashedSessionIsMarkedUnknown(testCase)
            first = testCase.createProcessor();
            first.run(PartsToProcess=1)
            record = first.ResultStore.loadData("ScalingProcessorRun");
            record.Sessions.Outcome = 'running';
            first.ResultStore.saveData("ScalingProcessorRun", record)

            second = testCase.createProcessor();
            second.run()

            testCase.verifyEqual({second.getRunRecord().Sessions.Outcome}, {'unknown', 'complete'})
        end

        function testSourceIsTracedToTheRunThatWroteIt(testCase)
            first = testCase.createProcessor();
            first.run()

            second = imagestack.ScalingProcessor(testCase.TargetPath, Verbose=false);
            second.run()

            source = second.getRunRecord().Source;
            testCase.verifyEqual(source.ProvenanceRunId, first.getRunRecord().RunId)
            testCase.verifyTrue(endsWith(source.ProvenanceFile, "target.raw.provenance.json"))
            testCase.verifyEqual(first.getRunRecord().Source.ProvenanceFile, '')
        end

        function testDamagedProvenanceOfSourceIsIgnored(testCase)
            writelines("not JSON", testCase.SourcePath + ".provenance.json")
            processor = testCase.createProcessor();
            processor.run()
            testCase.verifyEqual(processor.getRunRecord().Source.ProvenanceRunId, '')
        end

        function testListsStayLists(testCase)
            % jsonencode writes an array with one element as a scalar.
            processor = imagestack.FrameMeanProcessor(ones(4, 5), Verbose=false);
            processor.run()
            processor.exportProvenance(fullfile(testCase.Folder, "document.json"))

            json = regexprep(fileread(fullfile(testCase.Folder, "document.json")), '\s', '');
            testCase.verifySubstring(json, '"ContentSample":[')
            testCase.verifySubstring(json, '"Sessions":[{')
        end

        function testNonFiniteOptionsAreWrittenAsText(testCase)
            processor = imagestack.FrameMeanProcessor(ones(4, 5), Verbose=false, ...
                CustomOption=struct('Limits', [0, Inf], 'Threshold', NaN));
            processor.run()
            exportPath = fullfile(testCase.Folder, "document.json");
            processor.exportProvenance(exportPath)

            document = jsondecode(fileread(exportPath));
            testCase.verifyEqual(document.Options.CustomOption.Limits, {0; 'Inf'})
            testCase.verifyEqual(document.Options.CustomOption.Threshold, 'NaN')
        end

        function testExportBeforeARunIsAnError(testCase)
            processor = testCase.createProcessor();
            testCase.verifyError(@() processor.exportProvenance("document.json"), ...
                'IMAGESTACK:RunNotStarted')
        end

        function testFileWithoutProvenance(testCase)
            testCase.verifyEmpty(imagestack.processing.readProvenance(testCase.SourcePath))
        end

        function testRandomNumbersOfTheCallerAreNotChanged(testCase)
            state = rng();
            processor = testCase.createProcessor();
            processor.run()
            testCase.verifyEqual(rng(), state)
        end
    end

    methods (Access = private)
        function closeSource(testCase)
            testCase.Stack = [];
        end

        function processor = createProcessor(testCase, options)
            arguments
                testCase
                options.?imagestack.ScalingProcessor
            end
            optionPairs = namedargs2cell(options);
            processor = imagestack.ScalingProcessor(testCase.Stack, optionPairs{:}, ...
                ChunkLength=4, TargetFilePath=testCase.TargetPath, ...
                ResultStore=fullfile(testCase.Folder, "results"), Verbose=false);
        end
    end
end

function recordStatus(statuses, message, targetPath)
    if contains(message, "Processing part")
        document = imagestack.processing.readProvenance(targetPath);
        statuses(statuses.Count + 1) = document.Status; %#ok<NASGU> The map is a handle
    end
end
