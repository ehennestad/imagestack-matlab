# Processing a stack part by part

`imagestack.ImageStackProcessor` is the base class for a method that runs on an `imagestack.ImageStack` one part at a time. A part is a range of timepoints. Only one part is in memory, so the stack can be larger than the memory. The class needs MATLAB and no other toolbox.

It reads the parts, calls the method, writes the returned images to a target stack, saves the result of each part and merges the results. A run that stops can continue, and every run leaves a JSON file that says how its output was made.

## Write a processor

A subclass defines a name, a version and `processPart`. This one subtracts a constant from the images and returns the mean of each timepoint:

```matlab
classdef SubtractBaseline < imagestack.ImageStackProcessor
    properties (Constant)
        MethodName = "Subtract baseline"
        Version = "1"
    end

    properties
        Baseline (1,1) double = 100
    end

    properties (Transient)
        TargetFilePath (1,1) string = ""
    end

    methods
        function obj = SubtractBaseline(source, options)
            arguments
                source
                options.?SubtractBaseline
            end
            obj@imagestack.ImageStackProcessor(source, options)
        end
    end

    methods (Access = protected)
        function onInitialization(obj)
            stack = obj.SourceStack;
            stackSize = [stack.ImageHeight, stack.ImageWidth, stack.NumChannels, ...
                stack.NumPlanes, stack.NumTimepoints];
            obj.openTargetStack(obj.TargetFilePath, stackSize, stack.DataType)
        end

        function [data, result] = processPart(obj, data, part)
            data = data - obj.Baseline;
            result = reshape(mean(data, [1, 2]), [], numel(part.Timepoints))';
        end
    end
end
```

- `data` is always `height x width x channels x planes x timepoints`, whatever the dimension order of the stack.
- `part` holds the timepoints, channels and planes of the part, and its number.
- A public property is an option. It can be set in the constructor, and it is compared when a run resumes. A property that does not change the result, such as an output path, is declared `Transient`.
- Return `[]` for the images if there is no target stack, and `[]` for the result if there is none.

`help imagestack.ImageStackProcessor` lists the other methods that a subclass can override.

## Run it

```matlab
processor = SubtractBaseline("recording.tif", Baseline=80, ChunkLength=500, ...
    TargetFilePath="recording_subtracted.raw", ResultStore="recording_results");
processor.run()

subtracted = processor.TargetStack;
frameMeans = processor.Results{1};
```

`ChannelProcessingMode` and `PlaneProcessingMode` set which channels and planes are passed together. `"batch"` (default) passes all of them in one array, and `"serial"` passes one at a time. `ChannelProcessingMode="single"` passes `PrimaryChannel` only. `Results` has one row per plane iteration and one column per channel iteration.

A target is a `.raw`, `.bin` or `.dat` file, or an array in memory.

## Continue a run

`ResultStore` keeps a run record that marks each part when its images and its result are written. After an error, Ctrl-C or a crash of MATLAB, create the same processor and call `run` again. It processes the parts that are not marked.

Without a `ResultStore`, results are kept in memory, and a run can continue only with the same processor object. Set `ResultStore` to a folder to continue after MATLAB closes.

A run continues only if these are the same as in the stored run:

- the class of the processor and its `Version`
- every option
- the parts: `ChunkLength`, `TimepointInterval` and the channel and plane modes
- the class and size of the source, and the sum of the bytes of its first, middle and last timepoint

Otherwise `run` raises `IMAGESTACK:RunMismatch` and lists the differences. The path of the source is not compared, so the files can be moved.

| Call | What it does |
|---|---|
| `run()` | Continues the stored run, or starts a new run. |
| `run(Resume=false)` | Discards the stored run and starts over. Deletes the target file if it exists. |
| `run(PartsToProcess=3:5)` | Processes parts 3 to 5 only. |
| `run(PartsToProcess=3, RedoProcessedParts=true)` | Processes part 3 again. |

### What is not covered

- **Power loss or a crash of the operating system.** MATLAB cannot force a memory map or a MAT file to disk. The last parts can be marked as done while their images are missing. Process them again with `RedoProcessedParts=true`.
- **Two runs at the same time** with the same `ResultStore` and `ResultName`.
- **A source that changed outside the three sampled timepoints.** The change is not detected.
- **A `ResultStore` of your own whose `saveData` can leave half a file.** `FolderResultStore` writes a temporary file and renames it.

## See how a file was made

The run record is written as JSON next to a target file, as `<target file>.provenance.json`, and into the `ResultStore` as `<ResultName>Provenance`. It holds the processor and its version, the options, the parts, the source and target files, and the start, end and outcome of every call of `run`, with the MATLAB release and the toolbox version.

```matlab
document = imagestack.processing.readProvenance("recording_subtracted.raw");
document.Status             % 'complete', or 'incomplete' if parts are missing
document.Options            % struct with Baseline: 80
document.Source.FilePath    % the file it was made from
```

If the source file has such a document too, `document.Source.ProvenanceRunId` is the `RunId` of the run that made the source. The document holds no user name and no computer name, but it does hold the full paths of the files.
