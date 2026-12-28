function filePath = provenancePath(dataFilePath)
%provenancePath Path of the provenance document of a data file.

    filePath = [char(dataFilePath), '.provenance.json'];
end
