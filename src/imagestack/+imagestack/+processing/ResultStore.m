classdef (Abstract) ResultStore < handle
%ResultStore Where a processor saves its results, so that a run can resume.
%
%   An imagestack.ImageStackProcessor saves the result of each part, a
%   record of the parts that are done and the merged results through a
%   ResultStore. Running the same processing again with the same store
%   skips the parts that are done.
%
%   Subclasses implement three methods. name is a valid MATLAB variable
%   name; call assertValidName in saveData to check it.
%
%       saveData(obj, name, data)   Save data under name and replace what
%                                   was saved under it. A save that is
%                                   interrupted must leave the old data or
%                                   the new data, not a part of it
%       data = loadData(obj, name)  Return the data saved under name with
%                                   the class and size it was saved with.
%                                   Raise IMAGESTACK:ResultNotFound if
%                                   there is none
%       tf = hasData(obj, name)     True if data is saved under name
%
%   saveText and loadText save and load a document, such as the provenance
%   of a run. They call saveData and loadData. A store that can keep the
%   document as a readable file overrides them.
%
%   imagestack.processing.FolderResultStore saves files in a folder.
%   imagestack.processing.MemoryResultStore keeps results in memory.
%
%   See also imagestack.ImageStackProcessor

    methods (Abstract)
        saveData(obj, name, data)
        data = loadData(obj, name)
        tf = hasData(obj, name)
    end

    methods
        function saveText(obj, name, text)
        %saveText Save a text document under name.
            obj.saveData(name, text)
        end

        function text = loadText(obj, name)
        %loadText Return the text document saved under name.
            text = obj.loadData(name);
        end
    end

    methods (Static, Access = protected)
        function assertValidName(name)
            if ~isvarname(name)
                error('IMAGESTACK:InvalidResultName', ...
                    '"%s" is not a valid result name. Use a valid MATLAB variable name.', name)
            end
        end
    end
end
