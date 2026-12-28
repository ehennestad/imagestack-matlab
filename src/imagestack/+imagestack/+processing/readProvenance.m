function document = readProvenance(filePath)
%readProvenance Read how a data file was made by an ImageStackProcessor.
%
%   document = imagestack.processing.readProvenance(filePath) returns the
%   provenance document of the data file filePath as a struct. The document
%   is the file <filePath>.provenance.json, which
%   imagestack.ImageStackProcessor writes next to a target file. document is
%   [] if there is no such file.
%
%   document.Status is 'complete' if every part of the file was written, and
%   'incomplete' if the run stopped before that.
%
%   Example:
%       document = imagestack.processing.readProvenance("rec_cropped.raw");
%       document.Processor.Class    % class that wrote the file
%       document.Options            % its option values
%       document.Source.FilePath    % file it was made from
%
%   See also imagestack.ImageStackProcessor

    arguments
        filePath (1,1) string
    end

    provenancePath = imagestack.processing.internal.provenancePath(filePath);
    document = [];
    if isfile(provenancePath)
        document = jsondecode(fileread(provenancePath));
    end
end
