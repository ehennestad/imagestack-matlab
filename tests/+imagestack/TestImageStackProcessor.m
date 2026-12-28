classdef TestImageStackProcessor < matlab.unittest.TestCase
%TestImageStackProcessor Part-by-part processing in a single run.

    properties (TestParameter)
        ChannelMode = {"single", "serial", "batch"}
        PlaneMode = {"serial", "batch"}
        SourceType = {'memory', 'file'}
        Arrangement = {'YX', 'YXC', 'YXZ', 'YXT', 'YXCT', 'YXCZT', 'TYX', 'TZCXY', 'ZXTY'}
        InvalidChunkLength = struct('zero', 0, 'fraction', 2.5, 'infinite', Inf, 'negative', -1)
        InvalidInterval = struct('reversed', [5, 2], 'afterEnd', [12, 20], 'zero', [0, 5], ...
            'fraction', [1.5, 5], 'nan', [NaN, 5], 'infinite', [Inf, Inf])
        InvalidParts = struct('zero', 0, 'afterEnd', 4, 'fraction', 1.5, 'empty', [], 'text', "some")
    end

    properties
        Folder
    end

    methods (TestMethodSetup)
        function useTemporaryFolder(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(fixture.Folder);
        end
    end

    methods (Test) % Parts
        function testPartsCoverTimepointsInOrder(testCase)
            data = imagestack.ProcessorTestHelpers.createData();
            expected = frameMeans(data);
            % 11 timepoints, in lengths that divide the interval and not
            for chunkLength = [1, 4, 11, 50]
                processor = imagestack.FrameMeanProcessor(data, ChunkLength=chunkLength, ...
                    Verbose=false);
                processor.run()
                testCase.verifyEqual(processor.NumParts, ceil(11/chunkLength))
                testCase.verifyEqual(processor.Results, {expected})
            end
        end

        function testTimepointInterval(testCase)
            data = imagestack.ProcessorTestHelpers.createData();
            processor = imagestack.FrameMeanProcessor(data, ChunkLength=3, ...
                TimepointInterval=[3, 9], Verbose=false);

            processor.run()

            expected = frameMeans(data);
            testCase.verifyEqual(processor.Results, {expected(3:9, :)})
        end

        function testChunkLengthIsChosenWhenNaN(testCase)
            data = imagestack.ProcessorTestHelpers.createData();
            processor = imagestack.FrameMeanProcessor(data, Verbose=false);

            processor.run()

            testCase.verifyEqual(processor.Results, {frameMeans(data)})
            testCase.verifyEqual(processor.getRunRecord().Layout.ChunkLength, 11)
        end

        function testPartHasDocumentedSize(testCase, ChannelMode, PlaneMode)
            stack = imagestack.ProcessorTestHelpers.createStack();
            processor = imagestack.ScalingProcessor(stack, ChunkLength=4, Verbose=false, ...
                ChannelProcessingMode=ChannelMode, PlaneProcessingMode=PlaneMode);

            processor.run()

            numChannels = 1 + (ChannelMode == "batch");
            numPlanes = 1 + 2*(PlaneMode == "batch");
            partSizes = [5, 7, numChannels, numPlanes, 4; 5, 7, numChannels, numPlanes, 4; ...
                5, 7, numChannels, numPlanes, 3];
            numIterations = size(processor.ReceivedSizes, 1)/3;
            testCase.verifyEqual(processor.ReceivedSizes, repmat(partSizes, numIterations, 1))
        end

        function testBinsAreWrittenToTargetTimepoints(testCase)
            [stack, data] = imagestack.ProcessorTestHelpers.createStack();
            % Parts of 5 timepoints are rounded to 4, which is 2 bins.
            processor = imagestack.BinningProcessor(stack, BinSize=2, ChunkLength=5, Verbose=false);

            processor.run()

            % The data increases with time, so the maximum is the last timepoint.
            testCase.verifyEqual(processor.NumParts, 3)
            testCase.verifyEqual(imagestack.ProcessorTestHelpers.readAll(processor.TargetStack), ...
                data(:, :, :, :, 2:2:10))
        end
    end

    methods (Test) % Reading and writing
        function testTransformInEveryMode(testCase, SourceType, ChannelMode, PlaneMode)
            sourcePath = "";
            targetPath = "";
            if strcmp(SourceType, 'file')
                sourcePath = fullfile(testCase.Folder, "source.raw");
                targetPath = fullfile(testCase.Folder, "target.raw");
            end
            [stack, data] = imagestack.ProcessorTestHelpers.createStack('YXCZT', FilePath=sourcePath);
            processor = imagestack.ScalingProcessor(stack, Gain=3, ChunkLength=4, ...
                PrimaryChannel=2, ChannelProcessingMode=ChannelMode, ...
                PlaneProcessingMode=PlaneMode, TargetFilePath=targetPath, Verbose=false);

            processor.run()

            expected = data*3;
            if ChannelMode == "single"
                expected(:, :, 1, :, :) = 0;
            end
            testCase.verifyEqual(imagestack.ProcessorTestHelpers.readAll(processor.TargetStack), expected)
            testCase.verifyEqual(imagestack.ProcessorTestHelpers.readAll(stack), data)
        end

        function testTransformInEveryArrangement(testCase, SourceType, Arrangement)
            sourcePath = "";
            targetPath = "";
            if strcmp(SourceType, 'file')
                sourcePath = fullfile(testCase.Folder, "source.raw");
                targetPath = fullfile(testCase.Folder, "target.raw");
            end
            [stack, data] = imagestack.ProcessorTestHelpers.createStack(Arrangement, FilePath=sourcePath);
            processor = imagestack.ScalingProcessor(stack, Gain=2, ChunkLength=4, ...
                TargetFilePath=targetPath, Verbose=false);

            processor.run()

            testCase.verifyEqual(processor.TargetStack.DataDimensionOrder, Arrangement)
            testCase.verifyEqual( ...
                imagestack.ProcessorTestHelpers.readAll(processor.TargetStack), data*2)
            testCase.verifyEqual(processor.ReceivedSizes(1, 1:4), size(data, 1:4))
        end

        function testStackArrangementDoesNotMatter(testCase)
            [stack, data] = imagestack.ProcessorTestHelpers.createStack('YXCZT', ...
                StackArrangement='TZYXC');
            processor = imagestack.ScalingProcessor(stack, ChunkLength=4, Verbose=false);

            processor.run()

            testCase.verifyEqual( ...
                imagestack.ProcessorTestHelpers.readAll(processor.TargetStack), data*2)
        end

        function testTargetArrangement(testCase)
            [stack, data] = imagestack.ProcessorTestHelpers.createStack();
            targetPath = fullfile(testCase.Folder, "target.raw");
            processor = imagestack.ScalingProcessor(stack, ChunkLength=4, Verbose=false, ...
                TargetFilePath=targetPath, TargetArrangement='TCYXZ');

            processor.run()

            target = imagestack.ImageStack(char(targetPath));
            testCase.verifyEqual(target.DataDimensionOrder, 'TCYXZ')
            testCase.verifyEqual(imagestack.ProcessorTestHelpers.readAll(target), data*2)
        end

        function testSelectionOfSourceIsNotUsedOrChanged(testCase)
            [stack, data] = imagestack.ProcessorTestHelpers.createStack();
            stack.CurrentChannel = 2;
            stack.CurrentPlane = 3;
            processor = imagestack.FrameMeanProcessor(stack, ChunkLength=4, Verbose=false);

            processor.run()

            testCase.verifyEqual(processor.Results, {frameMeans(data)})
            testCase.verifyEqual([stack.CurrentChannel, stack.CurrentPlane], [2, 3])
        end

        function testSourceCanBeAFilePath(testCase)
            sourcePath = fullfile(testCase.Folder, "source.raw");
            [~, data] = imagestack.ProcessorTestHelpers.createStack('YXCZT', FilePath=sourcePath);

            processor = imagestack.FrameMeanProcessor(sourcePath, Verbose=false);
            processor.run()

            testCase.verifyEqual(processor.Results, {frameMeans(data)})
            testCase.verifyEqual(processor.SourceStack.Name, 'source')
        end

        function testLogicalSource(testCase)
            data = imagestack.ProcessorTestHelpers.createData() > 1000;
            processor = imagestack.PassThroughProcessor(data, ChunkLength=4, Verbose=false);

            processor.run()

            testCase.verifyEqual( ...
                imagestack.ProcessorTestHelpers.readAll(processor.TargetStack), data)
        end

        function testMetadataIsCopiedToTarget(testCase)
            stack = imagestack.ProcessorTestHelpers.createStack('TYX');
            stack.MetaData.PhysicalSizeX = 0.8;
            stack.MetaData.PhysicalSizeXUnit = 'micrometer';
            stack.MetaData.SampleRate = 31;
            targetPath = fullfile(testCase.Folder, "target.raw");
            processor = imagestack.ScalingProcessor(stack, Verbose=false, TargetFilePath=targetPath);

            processor.run()

            target = imagestack.ImageStack(char(targetPath));
            testCase.verifyEqual(target.MetaData.PhysicalSizeX, 0.8)
            testCase.verifyEqual(target.MetaData.PhysicalSizeXUnit, 'micrometer')
            testCase.verifyEqual(target.MetaData.SampleRate, 31, AbsTol=1e-9)
            testCase.verifyEqual(target.MetaData.DimensionArrangement, 'TYX')
        end
    end

    methods (Test) % Results, options and messages
        function testResultsHaveOneCellPerIteration(testCase)
            data = imagestack.ProcessorTestHelpers.createData();
            processor = imagestack.FrameMeanProcessor(data, ChunkLength=4, Verbose=false, ...
                ChannelProcessingMode="serial", PlaneProcessingMode="serial", PrimaryChannel=2);

            processor.run()

            testCase.verifySize(processor.Results, [3, 2])
            for iterationC = 1:2
                channel = processor.StackIterator.ChannelIterations{iterationC};
                for plane = 1:3
                    testCase.verifyEqual(processor.Results{plane, iterationC}, ...
                        frameMeans(data(:, :, channel, plane, :)))
                end
            end
        end

        function testMergeResultsOfSubclassIsUsed(testCase)
            data = imagestack.ProcessorTestHelpers.createData();
            processor = imagestack.FrameMeanProcessor(data, ChunkLength=4, SumParts=true, Verbose=false);

            processor.run()

            testCase.verifyEqual(processor.Results, {sum(frameMeans(data), 'all')})
        end

        function testOptionsAreThePublicNonTransientProperties(testCase)
            processor = imagestack.ScalingProcessor(ones(4, 4, 5), Gain=3);

            options = processor.getOptionsForTest();

            testCase.verifyEqual(sort(fieldnames(options)), sort({'Gain'; 'ChunkLength'; ...
                'TimepointInterval'; 'ChannelProcessingMode'; 'PlaneProcessingMode'; ...
                'PrimaryChannel'}))
            testCase.verifyEqual(options.Gain, 3)
        end

        function testProcessorsDoNotShareTheDefaultStore(testCase)
            first = imagestack.FrameMeanProcessor(ones(4, 4, 5), Verbose=false);
            second = imagestack.FrameMeanProcessor(zeros(4, 4, 5), Verbose=false);
            first.run()
            second.run()
            testCase.verifyEqual(second.Results, {zeros(5, 1)})
        end

        function testStatus(testCase)
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 5), ChunkLength=2, Verbose=false);
            testCase.verifyEqual(processor.Status, 'new')
            testCase.verifyEqual(processor.NumParts, 0)
            processor.run(PartsToProcess=1)
            testCase.verifyEqual(processor.Status, 'incomplete')
            processor.run()
            testCase.verifyEqual(processor.Status, 'complete')
        end

        function testMessagesGoToMessageFcn(testCase)
            log = containers.Map('KeyType', 'double', 'ValueType', 'char');
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 5), ChunkLength=3, ...
                MessageFcn=@(message) addMessage(log, message)); %#ok<NASGU> Used in evalc

            output = evalc('processor.run()');

            testCase.verifyEmpty(output)
            messages = string(values(log));
            testCase.verifyTrue(any(contains(messages, ...
                "Frame means: Processing part 2/2 (channel 1/1, plane 1/1, part 2/2)")))
        end

        function testVerboseIsOff(testCase)
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 5), Verbose=false); %#ok<NASGU> Used in evalc
            testCase.verifyEmpty(evalc('processor.run()'))
        end
    end

    methods (Test) % Errors
        function testInvalidPartDataIsAnError(testCase)
            stack = imagestack.ProcessorTestHelpers.createStack();
            for target = ["narrow", "otherClass"]
                processor = imagestack.PassThroughProcessor(stack, Target=target, Verbose=false);
                testCase.verifyError(@() processor.run(), 'IMAGESTACK:InvalidPartData')
            end
        end

        function testImagesWithoutTargetIsAnError(testCase)
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 5), ReturnImages=true, Verbose=false);
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:NoTargetStack')
        end

        function testTargetIsSourceIsAnError(testCase)
            sourcePath = fullfile(testCase.Folder, "source.raw");
            [stack, data] = imagestack.ProcessorTestHelpers.createStack('YXCZT', FilePath=sourcePath);

            processor = imagestack.PassThroughProcessor(stack, Target="source", Verbose=false);
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:TargetIsSource')

            % Resume=false deletes a target file, and must not delete the source.
            processor = imagestack.ScalingProcessor(stack, TargetFilePath=sourcePath, Verbose=false);
            testCase.verifyError(@() processor.run(Resume=false), 'IMAGESTACK:TargetIsSource')

            testCase.verifyEqual(imagestack.ProcessorTestHelpers.readAll(stack), data)
            testCase.verifyFalse(isfile(sourcePath + ".provenance.json"))
        end

        function testUnsupportedOptionValueIsAnError(testCase)
            for value = {@sin, datetime("now"), {1, @sin}, struct('A', @sin)}
                processor = imagestack.FrameMeanProcessor(ones(4, 4, 5), CustomOption=value{1}, ...
                    Verbose=false);
                testCase.verifyError(@() processor.run(), 'IMAGESTACK:UnsupportedOptionValue')
            end
        end

        function testUnsupportedTargetFileIsAnError(testCase)
            processor = imagestack.ScalingProcessor(ones(4, 4, 5), Verbose=false, ...
                TargetFilePath=fullfile(testCase.Folder, "target.tif"));
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:UnsupportedTargetFormat')

            processor = imagestack.ScalingProcessor(true(4, 4, 5), Verbose=false, ...
                TargetFilePath=fullfile(testCase.Folder, "target.raw"));
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:UnsupportedTargetFormat')
        end

        function testInvalidChunkLengthIsAnError(testCase, InvalidChunkLength)
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 11), ...
                ChunkLength=InvalidChunkLength, Verbose=false);
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:InvalidChunkLength')
        end

        function testInvalidTimepointIntervalIsAnError(testCase, InvalidInterval)
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 11), ...
                TimepointInterval=InvalidInterval, Verbose=false);
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:InvalidTimepointInterval')
        end

        function testInvalidPartsToProcessIsAnError(testCase, InvalidParts)
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 11), ChunkLength=4, Verbose=false);
            testCase.verifyError(@() processor.run(PartsToProcess=InvalidParts), ...
                'IMAGESTACK:InvalidPartsToProcess')
        end

        function testInvalidPrimaryChannelIsAnError(testCase)
            processor = imagestack.FrameMeanProcessor(ones(4, 4, 11), PrimaryChannel=2, Verbose=false);
            testCase.verifyError(@() processor.run(), 'IMAGESTACK:InvalidPrimaryChannel')
        end

        function testInvalidResultNameIsAnError(testCase)
            for resultName = ["not valid", string(repmat('a', 1, namelengthmax))]
                processor = imagestack.FrameMeanProcessor(ones(4, 4, 11), ResultName=resultName, ...
                    Verbose=false);
                testCase.verifyError(@() processor.run(), 'IMAGESTACK:InvalidResultName')
            end
        end

        function testInvalidResultStoreIsAnError(testCase)
            testCase.verifyError( ...
                @() imagestack.FrameMeanProcessor(ones(4, 4, 11), ResultStore=struct()), ...
                'IMAGESTACK:InvalidResultStore')
        end

        function testPartResultOfUnfinishedPartIsAnError(testCase)
            processor = imagestack.ScalingProcessor(ones(4, 4, 11), ChunkLength=4, Verbose=false);
            processor.run(PartsToProcess=2)
            testCase.verifyEqual(processor.getPartResultForTest(2, 1, 1).Timepoints, 5)
            testCase.verifyError(@() processor.getPartResultForTest(1, 1, 1), ...
                'IMAGESTACK:PartNotCompleted')
        end
    end
end

function means = frameMeans(data)
%frameMeans Mean of each image: one row per timepoint, one column per channel and plane.
    means = reshape(mean(double(data), [1, 2]), [], size(data, 5))';
end

function addMessage(log, message)
    log(log.Count + 1) = message; %#ok<NASGU> The map is a handle
end
