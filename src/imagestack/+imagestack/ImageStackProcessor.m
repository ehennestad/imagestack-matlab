classdef (Abstract) ImageStackProcessor < handle
%ImageStackProcessor Base class for methods that process an ImageStack part by part.
%
%   An ImageStackProcessor splits the timepoints of a source stack into
%   parts, reads one part at a time, passes it to processPart, writes the
%   returned images to an optional target stack, and saves the result of
%   each part. A stack of any size can be processed, because only one part
%   is in memory at a time. After the last part, the part results are merged
%   into Results.
%
%   processor = MyProcessor(source, Name=Value) creates a processor. source
%   is an imagestack.ImageStack, a file path or an array. The names are the
%   public properties of the processor.
%
%   processor.run() processes the parts that are not done.
%
%   RESUMING
%
%   A run record in ResultStore lists the parts that are done. It is saved
%   after each part, when the images and the result of the part are written.
%   After an error, Ctrl-C or a crash of MATLAB, run continues with the
%   first part that is not done. Set ResultStore to a folder to continue
%   after MATLAB closes.
%
%   A run continues only if the processor class and its Version, the
%   options, the parts and the source are those of the stored run.
%   Otherwise run raises IMAGESTACK:RunMismatch, which lists the
%   differences. run(Resume=false) discards the stored run and starts over.
%
%   PROVENANCE
%
%   The run record is also written as JSON: into ResultStore under
%   <ResultName>Provenance, and next to a target file as
%   <target file>.provenance.json. It holds the processor, its options, the
%   source, the target and the time and outcome of every call of run. See
%   imagestack.processing.readProvenance.
%
%   PARTS
%
%   A part is passed to processPart as a 5-D array in the dimension order
%   YXCZT (height, width, channels, planes, timepoints), whatever the
%   dimension order of the stack. ChannelProcessingMode and
%   PlaneProcessingMode choose which channels and planes are passed
%   together. "batch" passes all of them, "serial" passes one at a time, and
%   "single" (channels only) passes PrimaryChannel only. Each combination is
%   an iteration, see imagestack.ImageStackIterator. Results has one row per
%   plane iteration and one column per channel iteration.
%
%   SUBCLASSING
%
%   A subclass defines the constants MethodName and Version, and implements
%
%       [data, result] = processPart(obj, data, part)
%
%   part is a struct with the fields
%       Index, NumParts             Number of the part and number of parts
%       Timepoints                  Source timepoints of the part
%       TargetTimepoints            Timepoints of the target to write to
%       Channels, Planes            Channels and planes of the iteration
%       IterationC, IterationZ      Number of the channel and plane iteration
%
%   Return the images to write, or [] if there are none, and a result to
%   save, or []. The returned images have the class of the target stack.
%
%   A public property of the subclass is an option: it can be set in the
%   constructor and is compared when a run resumes. Declare a property
%   Transient if it does not affect the result, for example the path of the
%   target file. The constructor of a subclass is
%
%       function obj = MyProcessor(source, options)
%           arguments
%               source
%               options.?MyProcessor
%           end
%           obj@imagestack.ImageStackProcessor(source, options)
%       end
%
%   A subclass may override
%
%       onInitialization(obj)       runs in every call of run, before the
%                                   first part. Create the target stack
%                                   here with openTargetStack
%       onCompletion(obj)           runs when all parts are done and merged
%       mergeResults(obj, results)  combines the part results of one
%                                   iteration. The default concatenates
%                                   them vertically
%       adjustChunkLength(obj, n)   for example, rounds the number of
%                                   timepoints per part to a multiple
%       getTargetIndices(obj, part) timepoints of the target that a part is
%                                   written to. The default is the source
%                                   timepoints
%       getOptions(obj)             the options that define the result
%
%   Rules that make a subclass resumable:
%
%   1. processPart depends on its data, the options and the results of
%      other parts (getPartResult), and not on a value that an earlier call
%      left in a property, because a resumed run skips the earlier calls.
%      Compute a running total in mergeResults or onCompletion.
%   2. Output is the returned images and the returned result. A file that
%      the subclass writes on its own must be safe to write twice.
%   3. onInitialization runs in every call of run, and onCompletion can run
%      again after a stop. Both must be safe to repeat.
%   4. Processing a part again gives the same output. Change Version when
%      the same options give another output.
%
%   Example (a processor that computes the mean image of each part):
%
%       classdef PartMean < imagestack.ImageStackProcessor
%           properties (Constant)
%               MethodName = "Mean image of each part"
%               Version = "1"
%           end
%           methods
%               function obj = PartMean(source, options)
%                   arguments
%                       source
%                       options.?PartMean
%                   end
%                   obj@imagestack.ImageStackProcessor(source, options)
%               end
%           end
%           methods (Access = protected)
%               function [data, result] = processPart(~, data, ~)
%                   result = {mean(data, 5)};
%                   data = [];
%               end
%           end
%       end
%
%       processor = PartMean("recording.tif", ChunkLength=500, ResultStore="results");
%       processor.run()
%       partMeans = processor.Results{1};
%
%   See also imagestack.ImageStackIterator, imagestack.processing.ResultStore

    properties (Abstract, Constant)
        MethodName      % Name of the method, shown in messages
        Version         % Text. A stored run of another version does not resume
    end

    properties % Options that define the parts
        % Number of timepoints in a part. NaN chooses a length that keeps a
        % part at about 1/8 of the available memory, or takes the length of
        % the run that is resumed
        ChunkLength (1,1) double = NaN

        % First and last timepoint to process
        TimepointInterval (1,2) double = [1, Inf]

        % How channels are passed to processPart: "batch", "serial" or "single"
        ChannelProcessingMode (1,1) string ...
            {mustBeMember(ChannelProcessingMode, ["batch", "serial", "single"])} = "batch"

        % How planes are passed to processPart: "batch" or "serial"
        PlaneProcessingMode (1,1) string ...
            {mustBeMember(PlaneProcessingMode, ["batch", "serial"])} = "batch"

        % Channel processed in "single" mode, and first in "serial" mode
        PrimaryChannel (1,1) double = 1
    end

    properties (Transient) % Settings that do not affect the result
        % Where the run record and the results are saved: an
        % imagestack.processing.ResultStore, or the path of a folder. The
        % default store is in memory
        ResultStore

        % Prefix of the names that results are saved under. The default is
        % the class name without its namespace
        ResultName (1,1) string

        % Print progress messages
        Verbose (1,1) logical = true

        % Function that gets each message instead of the command window
        MessageFcn = []
    end

    properties (SetAccess = protected)
        SourceStack             % The imagestack.ImageStack that is processed
        TargetStack = []        % imagestack.ImageStack that processed images are written to, or []
        Results cell = {}       % Merged results: numPlaneIterations x numChannelIterations
        StackIterator = []      % imagestack.ImageStackIterator of the last run
    end

    properties (Dependent, SetAccess = private)
        Status                  % 'new' until run is called, then 'incomplete' or 'complete'
        NumParts                % Number of parts the timepoints are split into, 0 until run is called
    end

    properties (Constant, Access = private)
        RECORD_FORMAT_VERSION = 1
        LAYOUT_OPTIONS = {'ChunkLength', 'TimepointInterval', 'ChannelProcessingMode', ...
            'PlaneProcessingMode', 'PrimaryChannel'}
    end

    properties (Access = private)
        Record = []                             % Run record, see createRunRecord
        PartTimepoints cell = {}                % Source timepoints of each part
        MayReplaceTarget (1,1) logical = false  % True during run(Resume=false)
        IsSessionOpen (1,1) logical = false     % True while run works
        IsTargetReady (1,1) logical = false     % True when initializeTarget has checked the target
    end

    methods (Abstract, Access = protected)
        [data, result] = processPart(obj, data, part)
    end

    methods
        function obj = ImageStackProcessor(source, options)
        %ImageStackProcessor Create a processor for a source stack.
        %
        %   obj = ImageStackProcessor(source, options) uses source, an
        %   imagestack.ImageStack, a file path or an array. options is a
        %   struct whose fields are names of public properties.
            arguments
                source
                options (1,1) struct = struct()
            end
            obj.SourceStack = openSourceStack(source);

            % A handle object as property default would be shared by every
            % processor.
            obj.ResultStore = imagestack.processing.MemoryResultStore();
            obj.ResultName = regexp(class(obj), '[^.]+$', 'match', 'once');

            for name = string(fieldnames(options))'
                obj.(name) = options.(name);
            end
        end
    end

    methods (Sealed)
        function run(obj, options)
        %run Process the parts that are not done and merge the results.
        %
        %   run(obj) continues the run in ResultStore, or starts a new run
        %   if there is none.
        %
        %   run(obj, Name=Value) sets options that apply to this call only:
        %       Resume                false discards the stored run and starts
        %                             over. A target file that exists is
        %                             deleted. Default: true
        %       PartsToProcess        "all" (default) or a vector of part
        %                             numbers. They apply to every channel
        %                             and plane iteration
        %       RedoProcessedParts    true processes parts again that are
        %                             done. Default: false
            arguments
                obj
                options.Resume (1,1) logical = true
                options.PartsToProcess = "all"
                options.RedoProcessedParts (1,1) logical = false
            end

            storedRecord = [];
            if options.Resume
                storedRecord = obj.loadStoredRecord();
            end
            newRecord = obj.createRunRecord(storedRecord);
            partsToProcess = resolvePartsToProcess( ...
                options.PartsToProcess, newRecord.Layout.NumParts);
            isResumed = ~isempty(storedRecord);
            if isResumed
                obj.assertSameIdentity(storedRecord, newRecord)
                newRecord = continueRunRecord(newRecord, storedRecord);
            end

            isSameRunAsBefore = ~isempty(obj.Record) && strcmp(obj.Record.RunId, newRecord.RunId);
            if ~isSameRunAsBefore
                obj.TargetStack = [];
            end
            obj.Results = {};
            obj.Record = newRecord;
            obj.MayReplaceTarget = ~options.Resume;

            obj.startSession()
            % Ctrl-C does not run a catch block, but it clears this object.
            sessionCleanup = onCleanup(@() obj.endSession('stopped'));
            try
                obj.printRunSummary(isResumed)
                obj.initializeTarget()
                outcome = obj.processStack(partsToProcess, options.RedoProcessedParts);
            catch exception
                try
                    obj.endSession('failed', exception)
                catch closingException
                    exception = addCause(exception, closingException);
                end
                rethrow(exception)
            end
            obj.endSession(outcome)
        end

        function record = getRunRecord(obj)
        %getRunRecord Return the run record of the last run as a struct.
        %
        %   record.Completed is true for each part that is done, with size
        %   numParts x numPlaneIterations x numChannelIterations. record is
        %   [] until run is called.
            record = obj.Record;
        end

        function exportProvenance(obj, filePath)
        %exportProvenance Write the provenance document of the last run to a file.
        %
        %   An existing file is replaced.
            arguments
                obj
                filePath (1,1) string {mustBeNonzeroLengthText}
            end
            if isempty(obj.Record)
                error('IMAGESTACK:RunNotStarted', ...
                    'There is no run to describe. Call run first.')
            end
            imagestack.processing.internal.writeTextFile( ...
                imagestack.processing.internal.absolutePath(filePath), ...
                imagestack.processing.internal.encodeProvenance(obj.Record, obj.ResultName))
        end
    end

    methods % Set and get methods
        function set.ResultStore(obj, newValue)
            if ischar(newValue) || isstring(newValue)
                newValue = imagestack.processing.FolderResultStore(newValue);
            elseif ~isa(newValue, 'imagestack.processing.ResultStore')
                error('IMAGESTACK:InvalidResultStore', ...
                    'ResultStore must be a folder path or an imagestack.processing.ResultStore.')
            end
            obj.ResultStore = newValue;
        end

        % ImageStack overloads size, so a size in the property declaration
        % rejects a stack. The two methods below check the class instead.
        function set.SourceStack(obj, newValue)
            mustBeImageStack(newValue)
            obj.SourceStack = newValue;
        end

        function set.TargetStack(obj, newValue)
            if ~isequal(newValue, [])
                mustBeImageStack(newValue)
            end
            obj.TargetStack = newValue;
        end

        function value = get.Status(obj)
            if isempty(obj.Record)
                value = 'new';
            else
                value = obj.Record.Status;
            end
        end

        function value = get.NumParts(obj)
            if isempty(obj.Record)
                value = 0;
            else
                value = obj.Record.Layout.NumParts;
            end
        end
    end

    methods (Access = protected) % Methods that subclasses may override
        function onInitialization(~)
        end

        function onCompletion(~)
        end

        function merged = mergeResults(~, partResults)
        %mergeResults Combine the part results of one iteration.
        %
        %   partResults is a cell column with one element per part, [] for
        %   a part without a result.
            merged = cat(1, partResults{:});
        end

        function chunkLength = adjustChunkLength(~, chunkLength)
        end

        function timepoints = getTargetIndices(~, part)
            timepoints = part.Timepoints;
        end

        function options = getOptions(obj)
        %getOptions Return the options that define the result as a struct.
        %
        %   The options are the properties that are public to get and set
        %   and not Transient, Dependent, Constant or Hidden.
            options = struct();
            for property = reshape(metaclass(obj).PropertyList, 1, [])
                isPublic = isequal(property.GetAccess, 'public') ...
                    && isequal(property.SetAccess, 'public');
                isExcluded = property.Transient || property.Dependent ...
                    || property.Constant || property.Hidden;
                if isPublic && ~isExcluded
                    options.(property.Name) = obj.(property.Name);
                end
            end
        end
    end

    methods (Access = protected) % Methods that subclasses call
        function openTargetStack(obj, filePath, stackSize, dataType, options)
        %openTargetStack Create the target stack, or open it in a resumed run.
        %
        %   openTargetStack(obj, filePath, stackSize, dataType) creates a
        %   .raw, .bin or .dat file, or an array in memory if filePath is
        %   "". stackSize is [height, width, channels, planes, timepoints].
        %   Call this method from onInitialization.
        %
        %   openTargetStack(___, Name=Value) sets
        %       DataDimensionArrangement    Order of the dimensions in the
        %                                   file. Default: that of the
        %                                   source, plus the dimensions it
        %                                   lacks that are longer than 1
        %       CopyMetadata                true (default) copies physical
        %                                   sizes, times and channel
        %                                   descriptions from the source
        %
        %   A file that exists before a run starts raises
        %   IMAGESTACK:TargetStackExists. run(Resume=false) deletes it.
            arguments
                obj
                filePath (1,1) string
                stackSize (1,5) double {mustBeInteger, mustBePositive}
                dataType (1,1) string
                options.DataDimensionArrangement char = ''
                options.CopyMetadata (1,1) logical = true
            end

            isFile = strlength(filePath) > 0;
            if isFile
                filePath = imagestack.processing.internal.absolutePath(filePath);
                % The check comes before a file is deleted.
                obj.assertTargetIsNotSourceFile(filePath)
            end

            if ~isempty(obj.Record.Target)
                obj.reopenTargetStack(filePath)
                return
            end

            arrangement = options.DataDimensionArrangement;
            if isempty(arrangement)
                arrangement = obj.getDefaultTargetArrangement(stackSize);
            end
            if isFile
                obj.prepareTargetFile(filePath, dataType)
            end
            target = createStack(filePath, stackSize, dataType, arrangement);
            if options.CopyMetadata
                copyMetadata(obj.SourceStack, target)
            end
            obj.TargetStack = target;
            obj.Record.Target = imagestack.processing.internal.describeTarget(target);
            obj.Record.UnfinishedTargetPath = '';
            obj.saveRecord()
        end

        function result = getPartResult(obj, partIndex, iterationZ, iterationC)
        %getPartResult Return the saved result of a part that is done.
        %
        %   result = getPartResult(obj, partIndex) uses the current plane
        %   and channel iteration. result is [] if the part has no result.
            arguments
                obj
                partIndex (1,1) double
                iterationZ (1,1) double = obj.StackIterator.CurrentIterationZ
                iterationC (1,1) double = obj.StackIterator.CurrentIterationC
            end
            if ~obj.Record.Completed(partIndex, iterationZ, iterationC)
                error('IMAGESTACK:PartNotCompleted', ...
                    'Part %d of plane iteration %d and channel iteration %d is not done.', ...
                    partIndex, iterationZ, iterationC)
            end
            result = [];
            if obj.Record.HasResult(partIndex, iterationZ, iterationC)
                result = obj.ResultStore.loadData( ...
                    obj.getPartResultName(partIndex, iterationZ, iterationC));
            end
        end

        function data = readPart(~, stack, timepoints, channels, planes)
        %readPart Read images of a stack as a 5-D array in the order YXCZT.
            data = imagestack.processing.internal.readBlock(stack, timepoints, channels, planes);
        end

        function writePart(~, stack, data, timepoints, channels, planes)
        %writePart Write a 5-D array in the order YXCZT to images of a stack.
        %
        %   data has the class of the stack and one image for each
        %   combination of the given timepoints, channels and planes.
            assertDataFitsStack(stack, data, timepoints, channels, planes)
            imagestack.processing.internal.writeBlock(stack, data, timepoints, channels, planes)
        end

        function printMessage(obj, format, varargin)
        %printMessage Print a message, or pass it to MessageFcn.
            message = sprintf('%s: %s: %s', char(datetime('now'), 'HH:mm:ss'), ...
                obj.MethodName, sprintf(format, varargin{:}));
            if ~isempty(obj.MessageFcn)
                obj.MessageFcn(message)
            elseif obj.Verbose
                fprintf('%s\n', message)
            end
        end
    end

    methods (Access = private) % Setting up a run
        function record = loadStoredRecord(obj)
        %loadStoredRecord Load the run record in ResultStore, [] if there is none.
            record = [];
            if ~obj.ResultStore.hasData(obj.getRecordName())
                return
            end
            advice = 'Use another ResultName or ResultStore, or call run(Resume=false) to start over.';
            try
                record = obj.ResultStore.loadData(obj.getRecordName());
            catch loadException
                exception = MException('IMAGESTACK:RunRecordUnreadable', ...
                    'The stored run "%s" cannot be loaded. %s', obj.getRecordName(), advice);
                throw(addCause(exception, loadException))
            end
            isReadable = isstruct(record) && isfield(record, 'FormatVersion') ...
                && isequal(record.FormatVersion, obj.RECORD_FORMAT_VERSION);
            if ~isReadable
                error('IMAGESTACK:RunRecordUnreadable', ...
                    ['"%s" is not a run record that this version of the toolbox ', ...
                    'can read. %s'], obj.getRecordName(), advice)
            end
        end

        function record = createRunRecord(obj, storedRecord)
        %createRunRecord Describe a new run, and split the timepoints into parts.
        %
        %   The record is one struct that is saved after every part.
        %   Completed, HasResult and PartSeconds have one element per part,
        %   plane iteration and channel iteration.
            options = obj.getOptions();
            assertSupportedOptions(options)
            layout = obj.configureLayout(storedRecord);

            iterator = obj.StackIterator;
            partArraySize = [layout.NumParts, iterator.NumIterationsZ, iterator.NumIterationsC];
            timestamp = imagestack.processing.internal.utcTimestamp();
            record = struct( ...
                'FormatVersion', obj.RECORD_FORMAT_VERSION, ...
                'RunId', createRunId(), ...
                'Status', 'incomplete', ...
                'Processor', struct('Class', class(obj), 'Version', char(obj.Version), ...
                    'MethodName', char(obj.MethodName)), ...
                'Options', rmfield(options, intersect(obj.LAYOUT_OPTIONS, fieldnames(options))), ...
                'Layout', layout, ...
                'Source', imagestack.processing.internal.describeSource(obj.SourceStack), ...
                'Target', [], ...
                'UnfinishedTargetPath', '', ...
                'Completed', false(partArraySize), ...
                'HasResult', false(partArraySize), ...
                'PartSeconds', nan(partArraySize), ...
                'Sessions', [], ...
                'Created', timestamp, ...
                'Updated', timestamp, ...
                'Finished', '');
        end

        function layout = configureLayout(obj, storedRecord)
        %configureLayout Create the iterator and split the timepoints into parts.
            stack = obj.SourceStack;
            obj.StackIterator = imagestack.ImageStackIterator( ...
                stack.NumChannels, stack.NumPlanes, ...
                ChannelProcessingMode=obj.ChannelProcessingMode, ...
                PlaneProcessingMode=obj.PlaneProcessingMode, ...
                PrimaryChannel=obj.PrimaryChannel);

            interval = obj.resolveTimepointInterval();
            chunkLength = obj.resolveChunkLength(storedRecord);
            obj.PartTimepoints = stack.getChunkedFrameIndices( ...
                chunkLength, [], 'T', interval(1), interval(2));

            layout = struct( ...
                'TimepointInterval', interval, ...
                'ChunkLength', chunkLength, ...
                'NumParts', numel(obj.PartTimepoints), ...
                'ChannelProcessingMode', char(obj.ChannelProcessingMode), ...
                'PlaneProcessingMode', char(obj.PlaneProcessingMode), ...
                'PrimaryChannel', obj.PrimaryChannel);

            % The longest name is checked here, so that a run does not stop
            % when it saves the first result.
            longestName = obj.getPartResultName(layout.NumParts, ...
                obj.StackIterator.NumIterationsZ, obj.StackIterator.NumIterationsC);
            if ~isvarname(longestName)
                error('IMAGESTACK:InvalidResultName', ...
                    ['Results are saved under names like "%s", which is not a valid ', ...
                    'MATLAB variable name. Set ResultName to a shorter or valid name.'], longestName)
            end
        end

        function interval = resolveTimepointInterval(obj)
            numTimepoints = obj.SourceStack.NumTimepoints;
            interval = min(obj.TimepointInterval, [Inf, numTimepoints]);
            isValid = all(interval == round(interval)) && interval(1) >= 1 ...
                && interval(1) <= interval(2);
            if ~isValid || any(isnan(obj.TimepointInterval))
                error('IMAGESTACK:InvalidTimepointInterval', ...
                    ['TimepointInterval is [%g %g]. It must hold the first and the last ', ...
                    'timepoint to process, as integers from 1 to %d. The last can be Inf.'], ...
                    obj.TimepointInterval(1), obj.TimepointInterval(2), numTimepoints)
            end
        end

        function chunkLength = resolveChunkLength(obj, storedRecord)
            chunkLength = obj.ChunkLength;
            if isnan(chunkLength) && ~isempty(storedRecord)
                % The stored length is the result of adjustChunkLength.
                chunkLength = storedRecord.Layout.ChunkLength;
                return
            end
            if isnan(chunkLength)
                chunkLength = obj.SourceStack.chooseChunkLength('single');
            end
            assertValidChunkLength(chunkLength)
            chunkLength = obj.adjustChunkLength(chunkLength);
            assertValidChunkLength(chunkLength)
        end

        function assertSameIdentity(obj, storedRecord, newRecord)
            differences = imagestack.processing.internal.describeDifferences( ...
                getIdentity(storedRecord), getIdentity(newRecord));
            if ~isempty(differences)
                error('IMAGESTACK:RunMismatch', ...
                    ['The stored run "%s" cannot be continued, because it differs from ', ...
                    'this run:\n%s\nUndo the change, use another ResultName or ResultStore, ', ...
                    'or call run(Resume=false) to discard the stored run.'], ...
                    obj.getRecordName(), join("  " + differences, newline))
            end
        end
    end

    methods (Access = private) % Sessions: the calls of run that work on a run
        function startSession(obj)
            session = struct( ...
                'Started', imagestack.processing.internal.utcTimestamp(), ...
                'Ended', '', ...
                'Outcome', 'running', ...
                'PartsProcessed', 0, ...
                'MatlabRelease', ['R', version('-release')], ...
                'ToolboxVersion', getToolboxVersion(), ...
                'Platform', computer('arch'), ...
                'ErrorIdentifier', '', ...
                'ErrorMessage', '');
            obj.Record.Sessions = [obj.Record.Sessions, session];
            obj.IsSessionOpen = true;
            obj.IsTargetReady = false;
            obj.saveRecord()
            obj.writeProvenance()
        end

        function endSession(obj, outcome, exception)
        %endSession Record how the current call of run ended.
        %
        %   Does nothing when the session is closed, because the cleanup
        %   object of run calls it again after a normal return.
            if ~obj.IsSessionOpen
                return
            end
            obj.IsSessionOpen = false;

            obj.Record.Sessions(end).Ended = imagestack.processing.internal.utcTimestamp();
            obj.Record.Sessions(end).Outcome = outcome;
            if nargin == 3
                obj.Record.Sessions(end).ErrorIdentifier = exception.identifier;
                obj.Record.Sessions(end).ErrorMessage = exception.message;
            end
            obj.saveRecord()
            if ~strcmp(outcome, 'complete')
                obj.flushTarget()
            end
            obj.writeProvenance()
        end

        function saveRecord(obj)
            obj.Record.Updated = imagestack.processing.internal.utcTimestamp();
            obj.ResultStore.saveData(obj.getRecordName(), obj.Record)
        end

        function writeProvenance(obj)
        %writeProvenance Write the provenance to the store and next to a target file.
            json = imagestack.processing.internal.encodeProvenance(obj.Record, obj.ResultName);
            obj.ResultStore.saveText(obj.ResultName + "Provenance", json)
            if obj.hasTargetFile()
                filePath = imagestack.processing.internal.stackFilePath(obj.TargetStack);
                imagestack.processing.internal.writeTextFile( ...
                    imagestack.processing.internal.provenancePath(filePath), json)
            end
        end

        function flushTarget(obj)
        %flushTarget Save the metadata and the modification time of a target file.
            if ~obj.hasTargetFile()
                return
            end
            obj.TargetStack.Data.writeMetadata()
            if ismethod(obj.TargetStack.Data, 'updateLastModified')
                obj.TargetStack.Data.updateLastModified()
            end
        end
    end

    methods (Access = private) % Target stack
        function tf = hasTargetStack(obj)
            % ImageStack overloads size, so isempty is not used on a stack.
            tf = isa(obj.TargetStack, 'imagestack.ImageStack');
        end

        function tf = hasTargetFile(obj)
        %hasTargetFile True if the target is a file that the run may write to.
        %
        %   False until initializeTarget has checked the target, so that
        %   nothing is written next to the source or to a file of another
        %   run when the check fails.
            tf = obj.IsTargetReady && obj.hasTargetStack() && obj.TargetStack.IsVirtual;
        end

        function initializeTarget(obj)
        %initializeTarget Run onInitialization and check the target stack.
            obj.onInitialization()

            if ~obj.hasTargetStack()
                if ~isempty(obj.Record.Target)
                    error('IMAGESTACK:TargetStackMissing', ...
                        ['The stored run has a target stack, and onInitialization did ', ...
                        'not open it. Call run(Resume=false) to start over.'])
                end
                return
            end

            isSourceObject = obj.TargetStack == obj.SourceStack ...
                || obj.TargetStack.Data == obj.SourceStack.Data;
            if isSourceObject
                error('IMAGESTACK:TargetIsSource', ...
                    'The target stack is the source stack. A part that is overwritten cannot be processed again.')
            end
            target = imagestack.processing.internal.describeTarget(obj.TargetStack);
            if ~isempty(target.FilePath)
                obj.assertTargetIsNotSourceFile(target.FilePath)
            end
            if ~isempty(obj.Record.Target)
                assertSameTarget(obj.Record.Target, target)
            end
            obj.Record.Target = target;
            obj.IsTargetReady = true;
            obj.saveRecord()
            obj.writeProvenance()
        end

        function reopenTargetStack(obj, filePath)
        %reopenTargetStack Open the target stack that the run record names.
            isInMemory = isempty(obj.Record.Target.FilePath);
            isHeld = obj.hasTargetStack();
            if isInMemory
                if ~isHeld
                    error('IMAGESTACK:TargetStackMissing', ...
                        ['The target stack of the stored run was in memory and is gone. ', ...
                        'Call run(Resume=false) to start over.'])
                end
                return
            end
            if ~isfile(filePath)
                error('IMAGESTACK:TargetStackMissing', ...
                    ['The target file "%s" of the stored run does not exist. Restore it, ', ...
                    'or call run(Resume=false) to start over.'], filePath)
            end
            isHeldFile = isHeld && strcmp( ...
                imagestack.processing.internal.stackFilePath(obj.TargetStack), filePath);
            if ~isHeldFile
                obj.TargetStack = imagestack.ImageStack(char(filePath), ...
                    'DataDimensionArrangement', obj.Record.Target.DataDimensionArrangement);
            end
        end

        function prepareTargetFile(obj, filePath, dataType)
        %prepareTargetFile Check that a target file can be created.
        %
        %   The path is saved in the run record before the file is created.
        %   A file that a crash left half created is then known to belong
        %   to this run, and the next run replaces it.
            [folder, ~, extension] = fileparts(filePath);
            if ~ismember(lower(extension), [".raw", ".bin", ".dat"])
                error('IMAGESTACK:UnsupportedTargetFormat', ...
                    'A target file must have the extension .raw, .bin or .dat, not "%s".', extension)
            end
            fileDataTypes = ["uint8", "int8", "uint16", "int16", "uint32", "int32", ...
                "uint64", "int64", "single", "double"];
            if ~ismember(dataType, fileDataTypes)
                error('IMAGESTACK:UnsupportedTargetFormat', ...
                    'A target file cannot hold data of class %s.', dataType)
            end

            if isfile(filePath)
                isUnfinished = strcmp(obj.Record.UnfinishedTargetPath, filePath);
                if ~obj.MayReplaceTarget && ~isUnfinished
                    error('IMAGESTACK:TargetStackExists', ...
                        ['The target file "%s" exists and was not made by this run. ', ...
                        'Remove it, or call run(Resume=false) to replace it.'], filePath)
                end
                delete(filePath)
                provenancePath = imagestack.processing.internal.provenancePath(filePath);
                if isfile(provenancePath)
                    delete(provenancePath)
                end
            elseif ~isfolder(folder)
                mkdir(folder)
            end
            obj.Record.UnfinishedTargetPath = char(filePath);
            obj.saveRecord()
        end

        function arrangement = getDefaultTargetArrangement(obj, stackSize)
            letters = 'YXCZT';
            sourceArrangement = obj.SourceStack.DataDimensionOrder;
            isAdded = stackSize > 1 & ~ismember(letters, sourceArrangement);
            arrangement = [sourceArrangement, letters(isAdded)];
        end

        function assertTargetIsNotSourceFile(obj, filePath)
            sourcePath = imagestack.processing.internal.stackFilePath(obj.SourceStack);
            if ispc || ismac
                % The default file systems do not distinguish case.
                isSameFile = strcmpi(filePath, sourcePath);
            else
                isSameFile = strcmp(filePath, sourcePath);
            end
            if isSameFile
                error('IMAGESTACK:TargetIsSource', ...
                    ['The target file "%s" is the source file. A part that is overwritten ', ...
                    'cannot be processed again.'], filePath)
            end
        end
    end

    methods (Access = private) % Processing
        function outcome = processStack(obj, partsToProcess, redoProcessedParts)
        %processStack Process the requested parts of every iteration.
        %
        %   outcome is 'complete', or 'partial' if parts remain.
            if strcmp(obj.Record.Status, 'complete') && ~redoProcessedParts
                obj.Results = obj.ResultStore.loadData(obj.ResultName + "Results");
                obj.printMessage('All parts are done. Loaded the results of run %s.', obj.Record.RunId)
                outcome = 'complete';
                return
            end

            iterator = obj.StackIterator;
            numSkipped = 0;
            while iterator.hasMore()
                [iterationZ, iterationC] = iterator.next();
                for partIndex = partsToProcess
                    isDone = obj.Record.Completed(partIndex, iterationZ, iterationC);
                    if isDone && ~redoProcessedParts
                        numSkipped = numSkipped + 1;
                    else
                        obj.processOnePart(partIndex, iterationZ, iterationC)
                    end
                end
            end
            if numSkipped > 0
                obj.printMessage('Skipped %d parts that were done.', numSkipped)
            end

            numRemaining = nnz(~obj.Record.Completed);
            if numRemaining > 0
                obj.printMessage('%d parts remain. Call run to process them.', numRemaining)
                outcome = 'partial';
            else
                obj.completeRun()
                outcome = 'complete';
            end
        end

        function processOnePart(obj, partIndex, iterationZ, iterationC)
        %processOnePart Process one part and mark it as done.
        %
        %   The part is marked after its images and its result are saved. A
        %   stop at any point before that makes the next run process the
        %   part again.
            startTime = tic;
            part = obj.describePart(partIndex, iterationZ, iterationC);
            obj.printPartMessage(part)
            if obj.Record.Completed(partIndex, iterationZ, iterationC)
                obj.reopenPart(partIndex, iterationZ, iterationC)
            end

            data = obj.readPart(obj.SourceStack, part.Timepoints, part.Channels, part.Planes);
            [data, result] = obj.processPart(data, part);

            if ~isempty(data)
                if ~obj.hasTargetStack()
                    error('IMAGESTACK:NoTargetStack', ...
                        ['processPart returned images, and there is no target stack. Create ', ...
                        'one in onInitialization with openTargetStack, or return [].'])
                end
                obj.writePart(obj.TargetStack, data, part.TargetTimepoints, ...
                    part.Channels, part.Planes)
            end
            hasResult = ~isempty(result);
            if hasResult
                obj.ResultStore.saveData( ...
                    obj.getPartResultName(partIndex, iterationZ, iterationC), result)
            end

            obj.Record.Completed(partIndex, iterationZ, iterationC) = true;
            obj.Record.HasResult(partIndex, iterationZ, iterationC) = hasResult;
            obj.Record.PartSeconds(partIndex, iterationZ, iterationC) = toc(startTime);
            obj.Record.Sessions(end).PartsProcessed = obj.Record.Sessions(end).PartsProcessed + 1;
            obj.saveRecord()
        end

        function reopenPart(obj, partIndex, iterationZ, iterationC)
        %reopenPart Clear the mark of a part before it is processed again.
            wasComplete = strcmp(obj.Record.Status, 'complete');
            obj.Record.Completed(partIndex, iterationZ, iterationC) = false;
            obj.Record.HasResult(partIndex, iterationZ, iterationC) = false;
            obj.Record.PartSeconds(partIndex, iterationZ, iterationC) = NaN;
            obj.Record.Status = 'incomplete';
            obj.Record.Finished = '';
            obj.saveRecord()
            if wasComplete
                obj.writeProvenance()
            end
        end

        function completeRun(obj)
        %completeRun Merge the part results and mark the run as complete.
            [numParts, numIterationsZ, numIterationsC] = size(obj.Record.Completed);
            obj.Results = cell(numIterationsZ, numIterationsC);
            for iterationC = 1:numIterationsC
                for iterationZ = 1:numIterationsZ
                    partResults = cell(numParts, 1);
                    for partIndex = 1:numParts
                        partResults{partIndex} = obj.getPartResult(partIndex, iterationZ, iterationC);
                    end
                    obj.Results{iterationZ, iterationC} = obj.mergeResults(partResults);
                end
            end
            obj.ResultStore.saveData(obj.ResultName + "Results", obj.Results)
            obj.onCompletion()
            obj.flushTarget()

            obj.Record.Status = 'complete';
            obj.Record.Finished = imagestack.processing.internal.utcTimestamp();
            obj.saveRecord()
            obj.printMessage('Completed.')
        end

        function part = describePart(obj, partIndex, iterationZ, iterationC)
            part = struct( ...
                'Index', partIndex, ...
                'NumParts', obj.NumParts, ...
                'Timepoints', obj.PartTimepoints{partIndex}, ...
                'TargetTimepoints', [], ...
                'Channels', obj.StackIterator.CurrentChannel, ...
                'Planes', obj.StackIterator.CurrentPlane, ...
                'IterationC', iterationC, ...
                'IterationZ', iterationZ);
            part.TargetTimepoints = obj.getTargetIndices(part);
        end

        function name = getRecordName(obj)
            name = obj.ResultName + "Run";
        end

        function name = getPartResultName(obj, partIndex, iterationZ, iterationC)
            name = sprintf("%sPart%d_%d_%d", obj.ResultName, partIndex, iterationZ, iterationC);
        end

        function printRunSummary(obj, isResumed)
            layout = obj.Record.Layout;
            obj.printMessage('Source "%s": timepoints %d to %d in %d parts of up to %d.', ...
                obj.SourceStack.Name, layout.TimepointInterval(1), layout.TimepointInterval(2), ...
                layout.NumParts, layout.ChunkLength)
            obj.printMessage('%d channel iterations and %d plane iterations.', ...
                obj.StackIterator.NumIterationsC, obj.StackIterator.NumIterationsZ)
            if isResumed
                obj.printMessage('Continuing run %s: %d of %d parts are done.', obj.Record.RunId, ...
                    nnz(obj.Record.Completed), numel(obj.Record.Completed))
            elseif isa(obj.ResultStore, 'imagestack.processing.MemoryResultStore')
                obj.printMessage(['Results are kept in memory. Set ResultStore to a folder to ', ...
                    'resume after MATLAB closes.'])
            end
        end

        function printPartMessage(obj, part)
            iterator = obj.StackIterator;
            numPartsBefore = (iterator.CurrentIteration-1)*part.NumParts;
            obj.printMessage('Processing part %d/%d (channel %d/%d, plane %d/%d, part %d/%d)', ...
                numPartsBefore + part.Index, iterator.NumIterations*part.NumParts, ...
                part.IterationC, iterator.NumIterationsC, ...
                part.IterationZ, iterator.NumIterationsZ, part.Index, part.NumParts)
        end
    end
end

function stack = openSourceStack(source)
    if isa(source, 'imagestack.ImageStack')
        stack = source;
    elseif ischar(source) || isstring(source)
        filePath = imagestack.processing.internal.absolutePath(source);
        [~, name] = fileparts(filePath);
        stack = imagestack.ImageStack(char(filePath), 'Name', char(name));
    else
        stack = imagestack.ImageStack(source);
    end
end

function mustBeImageStack(value)
    if ~isa(value, 'imagestack.ImageStack')
        error('IMAGESTACK:InvalidStack', ...
            'The stack must be an imagestack.ImageStack, not a value of class %s.', class(value))
    end
end

function assertValidChunkLength(chunkLength)
    isValid = isscalar(chunkLength) && isfinite(chunkLength) ...
        && chunkLength == round(chunkLength) && chunkLength >= 1;
    if ~isValid
        error('IMAGESTACK:InvalidChunkLength', ...
            'ChunkLength is %g. It must be a positive integer, or NaN to choose one.', chunkLength)
    end
end

function partsToProcess = resolvePartsToProcess(partsToProcess, numParts)
%resolvePartsToProcess Convert "all" or a list of parts to increasing part numbers.
    if isequal(partsToProcess, "all")
        partsToProcess = 1:numParts;
        return
    end
    isValid = isnumeric(partsToProcess) && ~isempty(partsToProcess) ...
        && all(ismember(partsToProcess, 1:numParts), 'all');
    if ~isValid
        error('IMAGESTACK:InvalidPartsToProcess', ...
            'PartsToProcess must be "all" or part numbers from 1 to %d.', numParts)
    end
    partsToProcess = reshape(unique(double(partsToProcess)), 1, []);
end

function assertSupportedOptions(options)
%assertSupportedOptions Require option values that can be compared and written as JSON.
    for name = string(fieldnames(options))'
        if ~isSupportedOptionValue(options.(name))
            error('IMAGESTACK:UnsupportedOptionValue', ...
                ['The option %s holds a value of class %s. An option must be numeric, ', ...
                'logical, text, or a cell array or struct of those. Declare the property ', ...
                'Transient, or override getOptions to describe the value as text.'], ...
                name, class(options.(name)))
        end
    end
end

function tf = isSupportedOptionValue(value)
    if iscell(value)
        tf = all(cellfun(@isSupportedOptionValue, value), 'all');
    elseif isstruct(value)
        tf = isSupportedOptionValue(struct2cell(value));
    else
        tf = isnumeric(value) || islogical(value) || ischar(value) || isstring(value);
    end
end

function identity = getIdentity(record)
%getIdentity Fields of a run record that must be equal to continue a run.
%
%   The path of the source is left out, so a run continues after the source
%   file is moved.
    identity = struct( ...
        'Processor', rmfield(record.Processor, 'MethodName'), ...
        'Options', record.Options, ...
        'Layout', record.Layout, ...
        'Source', struct('DataType', record.Source.DataType, ...
            'Size', record.Source.Size, 'ContentSample', record.Source.ContentSample));
end

function record = continueRunRecord(record, storedRecord)
%continueRunRecord Copy the progress of a stored run to a new record.
    progressFields = {'RunId', 'Status', 'Target', 'UnfinishedTargetPath', ...
        'Completed', 'HasResult', 'PartSeconds', 'Sessions', 'Created', 'Finished'};
    for i = 1:numel(progressFields)
        record.(progressFields{i}) = storedRecord.(progressFields{i});
    end

    % A session that did not record its end was cut off when MATLAB crashed
    % or was closed.
    isRunning = strcmp({record.Sessions.Outcome}, 'running');
    [record.Sessions(isRunning).Outcome] = deal('unknown');
end

function runId = createRunId()
%createRunId Create an identifier from the UTC time and random digits.
%
%   The digits come from a separate stream, so the random numbers of the
%   caller do not change.
    stream = RandStream('mt19937ar', 'Seed', 'shuffle');
    time = datetime('now', 'TimeZone', 'UTC');
    runId = sprintf('%s-%04x', char(time, "yyyyMMdd'T'HHmmss'Z'"), randi(stream, [0, 65535]));
end

function toolboxVersion = getToolboxVersion()
    try
        toolboxVersion = imagestack.toolboxversion();
    catch
        % A toolbox without a readable Contents.m can still process data.
        toolboxVersion = 'unknown';
    end
end

function assertDataFitsStack(stack, data, timepoints, channels, planes)
    expectedSize = [stack.ImageHeight, stack.ImageWidth, ...
        numel(channels), numel(planes), numel(timepoints)];
    actualSize = size(data, 1:max(5, ndims(data)));
    if ~isequal(actualSize, expectedSize)
        error('IMAGESTACK:InvalidPartData', ...
            ['The images have size %s, and the selected images of the target stack have ', ...
            'size %s (height, width, channels, planes, timepoints).'], ...
            mat2str(actualSize), mat2str(expectedSize))
    end
    if ~strcmp(class(data), stack.DataType)
        error('IMAGESTACK:InvalidPartData', ...
            'The images have class %s, and the target stack has class %s. Convert them with cast.', ...
            class(data), stack.DataType)
    end
end

function assertSameTarget(storedTarget, target)
    [~, storedName, storedExtension] = fileparts(storedTarget.FilePath);
    [~, name, extension] = fileparts(target.FilePath);
    isSame = isequal(storedTarget.Size, target.Size) ...
        && strcmp(storedTarget.DataType, target.DataType) ...
        && strcmp([storedName, storedExtension], [name, extension]);
    if ~isSame
        error('IMAGESTACK:TargetStackMismatch', ...
            ['The target stack "%s" (%s, %s) differs from that of the stored run, "%s" ', ...
            '(%s, %s). Call run(Resume=false) to start over.'], ...
            [name, extension], mat2str(target.Size), target.DataType, ...
            [storedName, storedExtension], mat2str(storedTarget.Size), storedTarget.DataType)
    end
end

function stack = createStack(filePath, stackSize, dataType, arrangement)
%createStack Create an empty stack in a Binary file, or in memory if filePath is "".
    [~, dimensions] = ismember(arrangement, 'YXCZT');
    isLeftOut = ~ismember(1:5, dimensions);
    if any(stackSize(isLeftOut) > 1)
        error('IMAGESTACK:InvalidDimensionArrangement', ...
            'A stack of size %s (YXCZT) has more dimensions than the arrangement "%s" describes.', ...
            mat2str(stackSize), arrangement)
    end
    dataSize = stackSize(dimensions);

    if strlength(filePath) > 0
        [~, name] = fileparts(filePath);
        data = imagestack.virtual.Binary(char(filePath), dataSize, char(dataType), ...
            'DataDimensionArrangement', arrangement);
        stack = imagestack.ImageStack(data, 'Name', char(name));
    else
        stack = imagestack.ImageStack(repmat(cast(0, dataType), dataSize), ...
            'DataDimensionArrangement', arrangement);
    end
end

function copyMetadata(sourceStack, targetStack)
%copyMetadata Copy the metadata that does not depend on the size of the stack.
    propertyNames = ["PhysicalSizeX", "PhysicalSizeY", "PhysicalSizeZ", ...
        "PhysicalSizeXUnit", "PhysicalSizeYUnit", "PhysicalSizeZUnit", ...
        "TimeIncrement", "TimeIncrementUnit", "StartTime", "SpatialPosition", ...
        "ChannelDescription", "ChannelIndicator", "ChannelColor"];
    for name = propertyNames
        targetStack.MetaData.(name) = sourceStack.MetaData.(name);
    end
    if targetStack.IsVirtual
        targetStack.Data.writeMetadata()
    end
end
