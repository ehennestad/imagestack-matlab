classdef TestImageStackProcessorResume < matlab.unittest.TestCase
%TestImageStackProcessorResume Continuing a run after a stop at any point.
%
%   The target and the results of a resumed run are compared with those of a
%   run without a stop.

    properties (TestParameter)
        FailingPart = {1, 2, 3}
    end

    properties
        Folder
        Stack
        ExpectedImages
        ExpectedResults
    end

    methods (TestMethodSetup)
        function createSourceAndExpectedOutput(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(fixture.Folder);
            testCase.Stack = imagestack.ProcessorTestHelpers.createStack('YXCZT', ...
                FilePath=fullfile(testCase.Folder, "source.raw"));
            % A Binary writes its metadata file when it is deleted, which
            % needs the folder. Teardown runs before the folder is removed.
            testCase.addTeardown(@() testCase.closeSource())

            reference = imagestack.ScalingProcessor(testCase.Stack, ChunkLength=4, Verbose=false);
            reference.run()
            testCase.ExpectedImages = imagestack.ProcessorTestHelpers.readAll(reference.TargetStack);
            testCase.ExpectedResults = reference.Results;
        end
    end

    methods (Test) % Stops
        function testNewObjectContinuesAfterAnError(testCase, FailingPart)
            first = testCase.createFileProcessor(FailAtPart=FailingPart);
            testCase.verifyError(@() first.run(), 'TEST:PartFailed')
            testCase.verifyEqual(first.Status, 'incomplete')
            clear first

            second = testCase.createFileProcessor();
            second.run()

            testCase.verifyEqual(second.ProcessedParts(:, 1)', FailingPart:3)
            testCase.verifyOutput(second)
        end

        function testSameObjectContinuesInMemory(testCase)
            processor = imagestack.ScalingProcessor(testCase.Stack, ChunkLength=4, ...
                FailAtPart=2, Verbose=false);
            testCase.verifyError(@() processor.run(), 'TEST:PartFailed')

            processor.FailAtPart = NaN;
            processor.run()

            testCase.verifyEqual(processor.ProcessedParts(:, 1)', 1:3)
            testCase.verifyOutput(processor)
        end

        function testStopBetweenIterations(testCase)
            options = {'ChannelProcessingMode', "serial", 'PlaneProcessingMode', "serial"};
            reference = imagestack.ScalingProcessor(testCase.Stack, options{:}, ChunkLength=4, Verbose=false);
            reference.run()

            % 18 parts: save 11 of the record follows part 8 (a save at the
            % start, one when the target is created and one when it is checked).
            store = imagestack.FailingResultStore("ScalingProcessorRun", 11);
            processor = imagestack.ScalingProcessor(testCase.Stack, options{:}, ChunkLength=4, ...
                ResultStore=store, Verbose=false);
            testCase.verifyError(@() processor.run(), 'TEST:SaveFailed')
            numDone = nnz(store.loadData("ScalingProcessorRun").Completed);
            testCase.assertGreaterThan(numDone, 3)
            testCase.assertLessThan(numDone, 18)

            processor.run()

            testCase.verifyEqual(processor.Results, reference.Results)
            testCase.verifyOutputImages(processor)
        end

        function testStopBeforePartIsMarked(testCase)
            % The images and the result of part 2 are written, and saving the
            % record that marks it fails. Saves of the record: start, before
            % the target is created, target created, target checked, part 1,
            % part 2.
            store = imagestack.FailingResultStore("ScalingProcessorRun", 6);
            first = testCase.createFileProcessor(ResultStore=store);
            testCase.verifyError(@() first.run(), 'TEST:SaveFailed')
            testCase.verifyEqual(first.ProcessedParts(:, 1)', 1:2)
            testCase.verifyTrue(store.hasData("ScalingProcessorPart2_1_1"))
            clear first

            % The error closes the session, which saves the record with part
            % 2 marked. Clear the mark, as after a crash at this point.
            record = store.loadData("ScalingProcessorRun");
            record.Completed(2) = false;
            record.HasResult(2) = false;
            store.saveData("ScalingProcessorRun", record)

            second = testCase.createFileProcessor(ResultStore=store);
            second.run()

            testCase.verifyEqual(second.ProcessedParts(:, 1)', 2:3)
            testCase.verifyOutput(second)
        end

        function testStopWhileResultsAreMerged(testCase)
            store = imagestack.FailingResultStore("ScalingProcessorResults", 1);
            first = testCase.createFileProcessor(ResultStore=store);
            testCase.verifyError(@() first.run(), 'TEST:SaveFailed')
            testCase.verifyEqual(first.Status, 'incomplete')

            second = testCase.createFileProcessor(ResultStore=store);
            second.run()

            testCase.verifyEmpty(second.ProcessedParts)
            testCase.verifyEqual(second.NumCompletions, 1)
            testCase.verifyOutput(second)
        end

        function testStopInOnCompletion(testCase)
            first = testCase.createFileProcessor(FailAtCompletion=true);
            testCase.verifyError(@() first.run(), 'TEST:CompletionFailed')

            second = testCase.createFileProcessor();
            second.run()

            testCase.verifyEmpty(second.ProcessedParts)
            testCase.verifyEqual(second.NumCompletions, 1)
            testCase.verifyOutput(second)
        end

        function testPartsWithoutResultsAreNotProcessedAgain(testCase)
            processor = imagestack.PassThroughProcessor(testCase.Stack, ChunkLength=4, ...
                FailAtPart=3, Verbose=false);
            testCase.verifyError(@() processor.run(), 'TEST:PartFailed')
            testCase.verifyEqual(processor.NumProcessedParts, 2)

            processor.FailAtPart = NaN;
            processor.run()

            testCase.verifyEqual(processor.NumProcessedParts, 3)
            testCase.verifyEqual(processor.Results, {[]})
            testCase.verifyEqual( ...
                imagestack.ProcessorTestHelpers.readAll(processor.TargetStack), ...
                imagestack.ProcessorTestHelpers.readAll(testCase.Stack))
        end
    end

    methods (Test) % Repeated and partial runs
        function testCompleteRunIsNotProcessedAgain(testCase)
            first = testCase.createFileProcessor();
            first.run()
            clear first

            second = testCase.createFileProcessor();
            second.run()

            testCase.verifyEmpty(second.ProcessedParts)
            testCase.verifyEqual(second.NumCompletions, 0)
            testCase.verifyOutput(second)
        end

        function testPartsToProcess(testCase)
            processor = testCase.createFileProcessor();
            processor.run(PartsToProcess=[3, 1])
            testCase.verifyEqual(processor.ProcessedParts(:, 1)', [1, 3])
            testCase.verifyEqual(processor.Status, 'incomplete')
            testCase.verifyEmpty(processor.Results)

            processor.run()

            testCase.verifyEqual(processor.ProcessedParts(:, 1)', [1, 3, 2])
            testCase.verifyOutput(processor)
        end

        function testRedoProcessedParts(testCase)
            processor = testCase.createFileProcessor();
            processor.run()

            processor.run(PartsToProcess=2, RedoProcessedParts=true)

            testCase.verifyEqual(processor.ProcessedParts(:, 1)', [1, 2, 3, 2])
            testCase.verifyEqual(processor.NumCompletions, 2)
            testCase.verifyOutput(processor)
        end

        function testStopWhilePartIsRedone(testCase)
            first = testCase.createFileProcessor();
            first.run()
            first.FailAtPart = 2;
            testCase.verifyError(@() first.run(PartsToProcess=2, RedoProcessedParts=true), ...
                'TEST:PartFailed')
            testCase.verifyEqual(first.Status, 'incomplete')

            second = testCase.createFileProcessor();
            second.run()

            testCase.verifyEqual(second.ProcessedParts(:, 1)', 2)
            testCase.verifyOutput(second)
        end

        function testResultsOfDiscardedRunAreNotUsed(testCase)
            first = testCase.createFileProcessor(Gain=5);
            first.run()

            second = testCase.createFileProcessor(FailAtPart=2);
            testCase.verifyError(@() second.run(Resume=false), 'TEST:PartFailed')

            third = testCase.createFileProcessor();
            third.run()

            testCase.verifyEqual(third.ProcessedParts(:, 1)', 2:3)
            testCase.verifyOutput(third)
        end

        function testTwoRunsShareAStore(testCase)
            store = imagestack.processing.MemoryResultStore();
            first = imagestack.ScalingProcessor(testCase.Stack, Gain=2, ResultStore=store, ...
                ResultName="GainTwo", ChunkLength=4, Verbose=false);
            second = imagestack.ScalingProcessor(testCase.Stack, Gain=3, ResultStore=store, ...
                ResultName="GainThree", ChunkLength=4, Verbose=false);

            first.run()
            second.run()

            testCase.verifyTrue(store.hasData("GainTwoResults"))
            testCase.verifyTrue(store.hasData("GainThreeResults"))
        end
    end

    methods (Test) % Identity of a run
        function testOtherOptionsAreAMismatch(testCase)
            testCase.verifyMismatch("Options.Gain: 2 in the stored run, 3 now", {'Gain', 3})
        end

        function testOtherChunkLengthIsAMismatch(testCase)
            testCase.verifyMismatch("Layout.ChunkLength: 4 in the stored run, 5 now", {'ChunkLength', 5})
        end

        function testOtherModeIsAMismatch(testCase)
            testCase.verifyMismatch("Layout.ChannelProcessingMode", {'ChannelProcessingMode', "serial"})
        end

        function testOtherVersionIsAMismatch(testCase)
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)
            store = first.ResultStore;
            record = store.loadData("ScalingProcessorRun");
            record.Processor.Version = '0';
            store.saveData("ScalingProcessorRun", record)

            second = testCase.createFileProcessor();
            exception = testCase.captureError(@() second.run());

            testCase.verifyEqual(exception.identifier, 'IMAGESTACK:RunMismatch')
            testCase.verifySubstring(exception.message, 'Processor.Version')
        end

        function testOtherSourceIsAMismatch(testCase)
            % Same size and class, other content
            other = imagestack.ProcessorTestHelpers.createStack('YXCZT', Offset=1);
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)

            second = imagestack.ScalingProcessor(other, ChunkLength=4, Verbose=false, ...
                TargetFilePath=testCase.targetPath(), ResultStore=testCase.resultFolder());
            exception = testCase.captureError(@() second.run());

            testCase.verifyEqual(exception.identifier, 'IMAGESTACK:RunMismatch')
            testCase.verifySubstring(exception.message, 'Source.ContentSample')
        end

        function testMismatchChangesNothing(testCase)
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1:2)
            clear first

            second = testCase.createFileProcessor(Gain=3);
            testCase.verifyError(@() second.run(), 'IMAGESTACK:RunMismatch')

            third = testCase.createFileProcessor();
            third.run()
            testCase.verifyEqual(third.ProcessedParts(:, 1)', 3)
            testCase.verifyOutput(third)
        end

        function testChunkLengthNaNTakesTheStoredLength(testCase)
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)

            second = testCase.createFileProcessor(ChunkLength=NaN);
            second.run()

            testCase.verifyEqual(second.ProcessedParts(:, 1)', 2:3)
            testCase.verifyOutput(second)
        end

        function testMovedSourceAndTargetContinue(testCase)
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)
            clear first
            testCase.closeSource()

            newFolder = fullfile(testCase.Folder, "moved");
            mkdir(newFolder)
            for pattern = ["source.*", "target.*"]
                movefile(fullfile(testCase.Folder, pattern), newFolder)
            end

            second = imagestack.ScalingProcessor(fullfile(newFolder, "source.raw"), ...
                ChunkLength=4, TargetFilePath=fullfile(newFolder, "target.raw"), ...
                ResultStore=testCase.resultFolder(), Verbose=false);
            second.run()

            testCase.verifyEqual(second.ProcessedParts(:, 1)', 2:3)
            testCase.verifyOutput(second)
            record = second.getRunRecord();
            testCase.verifySubstring(record.Source.FilePath, 'moved')
            testCase.verifySubstring(record.Target.FilePath, 'moved')
        end

        function testUnreadableRecordIsAnError(testCase)
            store = imagestack.processing.FolderResultStore(testCase.resultFolder());
            store.saveData("ScalingProcessorRun", struct('FormatVersion', 99))
            processor = testCase.createFileProcessor();
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:RunRecordUnreadable')

            writelines("not a MAT file", store.getFilePath("ScalingProcessorRun"))
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:RunRecordUnreadable')

            processor.run(Resume=false)
            testCase.verifyOutput(processor)
        end
    end

    methods (Test) % Target file
        function testExistingTargetIsNotReplaced(testCase)
            writelines("other data", testCase.targetPath())
            processor = testCase.createFileProcessor();

            testCase.verifyError(@() processor.run(), 'IMAGESTACK:TargetStackExists')
            testCase.verifyEqual(readlines(testCase.targetPath(), EmptyLineRule="skip"), "other data")
            testCase.verifyFalse(isfile(testCase.targetPath() + ".provenance.json"))

            processor.run(Resume=false)
            testCase.verifyOutput(processor)
        end

        function testHalfCreatedTargetIsReplaced(testCase)
            % A crash while the target file is created leaves a file that
            % the record names as unfinished.
            store = imagestack.FailingResultStore("ScalingProcessorRun", 3);
            first = testCase.createFileProcessor(ResultStore=store);
            testCase.verifyError(@() first.run(), 'TEST:SaveFailed')
            clear first
            record = store.loadData("ScalingProcessorRun");
            record.Target = [];
            record.UnfinishedTargetPath = char(testCase.targetPath());
            store.saveData("ScalingProcessorRun", record)
            writelines("half a file", testCase.targetPath())

            second = testCase.createFileProcessor(ResultStore=store);
            second.run()

            testCase.verifyOutput(second)
        end

        function testMissingTargetIsAnError(testCase)
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)
            clear first
            delete(testCase.targetPath())

            second = testCase.createFileProcessor();
            testCase.verifyError(@() second.run(), 'IMAGESTACK:TargetStackMissing')
            testCase.verifyFalse(isfile(testCase.targetPath()))

            second.run(Resume=false)
            testCase.verifyOutput(second)
        end

        function testTargetInMemoryOfAnotherObjectIsMissing(testCase)
            store = imagestack.processing.MemoryResultStore();
            options = {'ChunkLength', 4, 'ResultStore', store, 'Verbose', false};
            first = imagestack.ScalingProcessor(testCase.Stack, options{:});
            first.run(PartsToProcess=1)

            second = imagestack.ScalingProcessor(testCase.Stack, options{:});
            testCase.verifyError(@() second.run(), 'IMAGESTACK:TargetStackMissing')
        end

        function testOtherTargetFileIsAMismatch(testCase)
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)
            otherPath = fullfile(testCase.Folder, "other.raw");
            imagestack.ProcessorTestHelpers.createStack('YXCZT', FilePath=otherPath);

            second = testCase.createFileProcessor(TargetFilePath=otherPath);

            testCase.verifyError(@() second.run(), 'IMAGESTACK:TargetStackMismatch')
            testCase.verifyFalse(isfile(otherPath + ".provenance.json"))
        end

        function testResizedTargetIsAMismatch(testCase)
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)
            clear first
            delete(testCase.targetPath())
            imagestack.virtual.Binary(char(testCase.targetPath()), [5, 7, 2, 3, 10], 'uint16', ...
                'DataDimensionArrangement', 'YXCZT');

            second = testCase.createFileProcessor();
            testCase.verifyError(@() second.run(), 'IMAGESTACK:TargetStackMismatch')
        end
    end

    methods (Access = private)
        function closeSource(testCase)
            testCase.Stack = [];
        end

        function processor = createFileProcessor(testCase, options)
        %createFileProcessor Processor with a target file and a result folder.
            arguments
                testCase
                options.?imagestack.ScalingProcessor
            end
            defaults = struct('ChunkLength', 4, 'TargetFilePath', testCase.targetPath(), ...
                'ResultStore', testCase.resultFolder(), 'Verbose', false);
            for name = string(fieldnames(options))'
                defaults.(name) = options.(name);
            end
            arguments_ = namedargs2cell(defaults);
            processor = imagestack.ScalingProcessor(testCase.Stack, arguments_{:});
        end

        function filePath = targetPath(testCase)
            filePath = fullfile(testCase.Folder, "target.raw");
        end

        function folder = resultFolder(testCase)
            folder = fullfile(testCase.Folder, "results");
        end

        function verifyOutput(testCase, processor)
            testCase.verifyEqual(processor.Status, 'complete')
            testCase.verifyEqual(processor.Results, testCase.ExpectedResults)
            testCase.verifyOutputImages(processor)
        end

        function verifyOutputImages(testCase, processor)
            testCase.verifyEqual( ...
                imagestack.ProcessorTestHelpers.readAll(processor.TargetStack), testCase.ExpectedImages)
        end

        function verifyMismatch(testCase, expectedText, options)
        %verifyMismatch Verify that a run with other options does not resume.
            first = testCase.createFileProcessor();
            first.run(PartsToProcess=1)
            clear first

            second = testCase.createFileProcessor(options{:});
            exception = testCase.captureError(@() second.run());
            testCase.verifyEqual(exception.identifier, 'IMAGESTACK:RunMismatch')
            testCase.verifySubstring(exception.message, expectedText)

            second.run(Resume=false)
            testCase.verifyEqual(second.Status, 'complete')
            testCase.verifyEqual( ...
                imagestack.ProcessorTestHelpers.readAll(second.TargetStack), ...
                imagestack.ProcessorTestHelpers.readAll(testCase.Stack)*second.Gain)
        end

        function exception = captureError(testCase, functionHandle)
            exception = MException.empty;
            try
                functionHandle()
            catch exception
            end
            testCase.assertNotEmpty(exception, 'No error was raised.')
        end
    end
end
