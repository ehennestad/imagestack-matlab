function source = describeSource(stack)
%describeSource Describe the source stack of a run for its run record.
%
%   DataType, Size and ContentSample identify the data. The other fields
%   say where it was read from.

    import imagestack.processing.internal.*

    filePath = stackFilePath(stack);
    [fileBytes, fileModified] = describeFile(filePath);
    [provenanceFile, provenanceRunId] = findProvenance(filePath);

    source = struct( ...
        'Name', stack.Name, ...
        'BackendClass', class(stack.Data), ...
        'FilePath', filePath, ...
        'FileBytes', fileBytes, ...
        'FileModified', fileModified, ...
        'DataType', stack.DataType, ...
        'Size', stackSize(stack), ...
        'DataDimensionArrangement', stack.DataDimensionOrder, ...
        'StackDimensionArrangement', stack.DimensionOrder, ...
        'ContentSample', sampleContent(stack), ...
        'ProvenanceFile', provenanceFile, ...
        'ProvenanceRunId', provenanceRunId);
end

function [fileBytes, fileModified] = describeFile(filePath)
    fileBytes = [];
    fileModified = '';
    if isfile(filePath)
        listing = dir(filePath);
        fileBytes = listing.bytes;
        modified = datetime(listing.datenum, 'ConvertFrom', 'datenum', 'TimeZone', 'local');
        fileModified = imagestack.processing.internal.utcTimestamp(modified);
    end
end

function [provenanceFile, runId] = findProvenance(filePath)
%findProvenance Provenance document and run that wrote the source file.
    provenanceFile = '';
    runId = '';
    if isempty(filePath)
        return
    end
    try
        document = imagestack.processing.readProvenance(filePath);
    catch
        % A damaged document of an earlier run does not affect the data, so
        % the source counts as a file without provenance.
        return
    end
    if isfield(document, 'RunId')
        provenanceFile = imagestack.processing.internal.provenancePath(filePath);
        runId = document.RunId;
    end
end

function contentSample = sampleContent(stack)
%sampleContent Sum of the bytes of the first, middle and last timepoint.
%
%   The sums are integers below 2^53, so they are exact and the same on
%   every machine.
    numTimepoints = stack.NumTimepoints;
    timepoints = unique([1, ceil(numTimepoints/2), numTimepoints]);
    contentSample = zeros(1, numel(timepoints));
    for i = 1:numel(timepoints)
        images = imagestack.processing.internal.readBlock( ...
            stack, timepoints(i), 1:stack.NumChannels, 1:stack.NumPlanes);
        if islogical(images)
            images = uint8(images);
        end
        contentSample(i) = sum(typecast(images(:), 'uint8'), 'double');
    end
end
