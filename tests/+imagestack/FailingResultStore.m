classdef FailingResultStore < imagestack.processing.MemoryResultStore
%FailingResultStore Memory result store for tests that fails at one save.
%
%   store = FailingResultStore(name, saveNumber) raises TEST:SaveFailed the
%   saveNumber-th time that data is saved under name, and saves nothing then.

    properties (SetAccess = immutable)
        FailingName (1,1) string
        FailingSaveNumber (1,1) double
    end

    properties (SetAccess = private)
        NumSaves (1,1) double = 0       % Number of saves under FailingName
    end

    methods
        function obj = FailingResultStore(name, saveNumber)
            obj.FailingName = name;
            obj.FailingSaveNumber = saveNumber;
        end

        function saveData(obj, name, data)
            if strcmp(name, obj.FailingName)
                obj.NumSaves = obj.NumSaves + 1;
                if obj.NumSaves == obj.FailingSaveNumber
                    error('TEST:SaveFailed', 'Saving "%s" failed.', name)
                end
            end
            saveData@imagestack.processing.MemoryResultStore(obj, name, data)
        end
    end
end
