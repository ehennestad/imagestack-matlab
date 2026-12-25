classdef MemoryResultStore < imagestack.processing.ResultStore
%MemoryResultStore Keep processing results in memory.
%
%   store = imagestack.processing.MemoryResultStore() creates an empty
%   store. Results last as long as the store object. An
%   imagestack.ImageStackProcessor that is given no other store uses one, so
%   its run can resume in the same MATLAB session but not after MATLAB closes.
%
%   See also imagestack.processing.FolderResultStore

    properties (Access = private)
        Data struct = struct()
    end

    methods
        function saveData(obj, name, data)
            arguments
                obj
                name (1,1) string
                data
            end
            obj.assertValidName(name)
            obj.Data.(name) = data;
        end

        function data = loadData(obj, name)
            arguments
                obj
                name (1,1) string
            end
            if ~obj.hasData(name)
                error('IMAGESTACK:ResultNotFound', 'No result is saved under "%s".', name)
            end
            data = obj.Data.(name);
        end

        function tf = hasData(obj, name)
            arguments
                obj
                name (1,1) string
            end
            tf = isfield(obj.Data, name);
        end
    end
end
