classdef TestImageStackIterator < matlab.unittest.TestCase
%TestImageStackIterator Channels and planes of each iteration.

    properties (TestParameter)
        % Channels and planes of each iteration, in the order of next
        ModeCase = struct( ...
            'serialSerial', struct('Channels', "serial", 'Planes', "serial", ...
                'Expected', {{1, 1; 1, 2; 1, 3; 2, 1; 2, 2; 2, 3}}), ...
            'serialBatch', struct('Channels', "serial", 'Planes', "batch", ...
                'Expected', {{1, 1:3; 2, 1:3}}), ...
            'batchSerial', struct('Channels', "batch", 'Planes', "serial", ...
                'Expected', {{1:2, 1; 1:2, 2; 1:2, 3}}), ...
            'batchBatch', struct('Channels', "batch", 'Planes', "batch", ...
                'Expected', {{1:2, 1:3}}), ...
            'singleSerial', struct('Channels', "single", 'Planes', "serial", ...
                'Expected', {{1, 1; 1, 2; 1, 3}}), ...
            'singleBatch', struct('Channels', "single", 'Planes', "batch", ...
                'Expected', {{1, 1:3}}))
        StackShape = struct('oneImage', [1, 1], 'channels', [2, 1], 'planes', [1, 3])
        ChannelMode = {"single", "serial", "batch"}
        PlaneMode = {"serial", "batch"}
    end

    methods (Test)
        function testIterationValues(testCase, ModeCase)
            iterator = imagestack.ImageStackIterator(2, 3, ...
                ChannelProcessingMode=ModeCase.Channels, PlaneProcessingMode=ModeCase.Planes);

            testCase.verifyEqual(collectIterations(iterator), ModeCase.Expected)
            testCase.verifyEqual(iterator.NumIterations, size(ModeCase.Expected, 1))
        end

        function testEveryImageIsVisitedOnce(testCase, StackShape, ChannelMode, PlaneMode)
            iterator = imagestack.ImageStackIterator(StackShape(1), StackShape(2), ...
                ChannelProcessingMode=ChannelMode, PlaneProcessingMode=PlaneMode);

            numVisits = zeros(StackShape);
            iterations = collectIterations(iterator);
            for i = 1:size(iterations, 1)
                numVisits(iterations{i, :}) = numVisits(iterations{i, :}) + 1;
            end

            expected = ones(StackShape);
            if ChannelMode == "single"
                expected(2:end, :) = 0;
            end
            testCase.verifyEqual(numVisits, expected)
        end

        function testPrimaryChannelIsFirst(testCase)
            iterator = imagestack.ImageStackIterator(4, 1, PrimaryChannel=3);
            testCase.verifyEqual(iterator.ChannelIterations, {3, 1, 2, 4})

            iterator.ChannelProcessingMode = "single";
            testCase.verifyEqual(iterator.ChannelIterations, {3})
        end

        function testIterationNumbers(testCase)
            iterator = imagestack.ImageStackIterator(2, 3);
            testCase.verifyEqual(iterator.CurrentIteration, 0)

            for expectedIteration = 1:6
                testCase.verifyTrue(iterator.hasMore())
                [iterationZ, iterationC] = iterator.next();
                testCase.verifyEqual(iterator.CurrentIteration, expectedIteration)
                testCase.verifyEqual([iterationZ, iterationC], ...
                    [iterator.CurrentIterationZ, iterator.CurrentIterationC])
            end
            testCase.verifyFalse(iterator.hasMore())
        end

        function testNextAfterTheEndKeepsTheState(testCase)
            iterator = imagestack.ImageStackIterator(1, 2);
            iterator.next();
            iterator.next();

            testCase.verifyError(@() iterator.next(), 'IMAGESTACK:NoMoreIterations')
            testCase.verifyEqual(iterator.CurrentIteration, 2)
            testCase.verifyEqual(iterator.CurrentPlane, 2)
        end

        function testResetStartsAgain(testCase)
            iterator = imagestack.ImageStackIterator(2, 2);
            first = collectIterations(iterator);

            iterator.reset()

            testCase.verifyEqual(iterator.CurrentIteration, 0)
            testCase.verifyEqual(collectIterations(iterator), first)
        end

        function testModesCannotChangeWhileRunning(testCase)
            iterator = imagestack.ImageStackIterator(2, 2);
            iterator.next();

            testCase.verifyError(@() assign(iterator, 'ChannelProcessingMode', "batch"), ...
                'IMAGESTACK:IteratorRunning')
            testCase.verifyError(@() assign(iterator, 'PlaneProcessingMode', "batch"), ...
                'IMAGESTACK:IteratorRunning')
            testCase.verifyError(@() assign(iterator, 'PrimaryChannel', 2), ...
                'IMAGESTACK:IteratorRunning')

            iterator.reset()
            iterator.PlaneProcessingMode = "batch";
            testCase.verifyEqual(iterator.NumIterations, 2)
        end

        function testInvalidPrimaryChannelIsAnError(testCase)
            for channel = [0, 3, 1.5, NaN]
                testCase.verifyError( ...
                    @() imagestack.ImageStackIterator(2, 1, PrimaryChannel=channel), ...
                    'IMAGESTACK:InvalidPrimaryChannel')
            end
        end
    end
end

function iterations = collectIterations(iterator)
    iterations = cell(iterator.NumIterations, 2);
    for i = 1:iterator.NumIterations
        iterator.next();
        iterations(i, :) = {iterator.CurrentChannel, iterator.CurrentPlane};
    end
end

function assign(object, propertyName, value)
    object.(propertyName) = value;
end
