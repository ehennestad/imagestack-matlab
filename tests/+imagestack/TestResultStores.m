classdef TestResultStores < matlab.unittest.TestCase
%TestResultStores Saving and loading results in the two result stores.

    properties (TestParameter)
        StoreType = {'Memory', 'Folder'}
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

    methods (Test)
        function testRoundTrip(testCase, StoreType)
            store = testCase.createStore(StoreType);
            values = {struct('Shifts', rand(5, 2), 'Names', {{'a', 'b'}}), single(pi), ...
                uint16(1:3)', "text", 'text', true(2, 0), {1, 'a'}, []};
            for i = 1:numel(values)
                testCase.verifyFalse(store.hasData("result" + i))
                store.saveData("result" + i, values{i})
                testCase.verifyTrue(store.hasData("result" + i))
                testCase.verifyEqual(store.loadData("result" + i), values{i})
            end
        end

        function testSaveReplacesData(testCase, StoreType)
            store = testCase.createStore(StoreType);
            store.saveData("result", 1:10)
            store.saveData("result", "new")
            testCase.verifyEqual(store.loadData("result"), "new")
        end

        function testMissingResultIsAnError(testCase, StoreType)
            store = testCase.createStore(StoreType);
            testCase.verifyError(@() store.loadData("none"), 'IMAGESTACK:ResultNotFound')
            testCase.verifyError(@() store.loadText("none"), 'IMAGESTACK:ResultNotFound')
        end

        function testInvalidNameIsAnError(testCase, StoreType)
            store = testCase.createStore(StoreType);
            for name = ["not valid", "../escape", ""]
                testCase.verifyError(@() store.saveData(name, 1), 'IMAGESTACK:InvalidResultName')
                testCase.verifyError(@() store.saveText(name, "a"), 'IMAGESTACK:InvalidResultName')
            end
        end

        function testTextRoundTrip(testCase, StoreType)
            store = testCase.createStore(StoreType);
            text = sprintf('{\n  "Path": "C:\\\\data\\\\måling 100%%"\n}');
            store.saveText("document", text)
            testCase.verifyEqual(char(store.loadText("document")), text)
        end

        function testFolderStoreIsReadByAnotherObject(testCase)
            store = testCase.createStore('Folder');
            testCase.verifyFalse(isfolder(store.Folder))
            store.saveData("result", 42)

            other = imagestack.processing.FolderResultStore(store.Folder);
            testCase.verifyEqual(other.loadData("result"), 42)
        end

        function testFolderStoreLeavesOnlyNamedFiles(testCase)
            store = testCase.createStore('Folder');
            store.saveData("result", 1)
            store.saveData("result", 2)
            store.saveText("document", "{}")

            listing = dir(store.Folder);
            fileNames = sort(string({listing(~[listing.isdir]).name}));
            testCase.verifyEqual(fileNames, ["document.json", "result.mat"])
            testCase.verifyEqual(fileread(fullfile(store.Folder, "document.json")), '{}')
        end

        function testFolderStoreKeepsItsFolder(testCase)
            % A relative path is resolved when the store is created.
            testCase.applyFixture( ...
                matlab.unittest.fixtures.CurrentFolderFixture(testCase.Folder));
            store = imagestack.processing.FolderResultStore("results");
            mkdir(testCase.Folder, "elsewhere")
            cd(fullfile(testCase.Folder, "elsewhere"))

            store.saveData("result", 1)

            testCase.verifyTrue(isfile(fullfile(testCase.Folder, "results", "result.mat")))
        end
    end

    methods (Access = private)
        function store = createStore(testCase, storeType)
            switch storeType
                case 'Memory'
                    store = imagestack.processing.MemoryResultStore();
                case 'Folder'
                    store = imagestack.processing.FolderResultStore( ...
                        fullfile(testCase.Folder, "results"));
            end
        end
    end
end
