function differences = describeDifferences(stored, current, name)
%describeDifferences List the fields in which two structs differ.
%
%   differences = describeDifferences(stored, current) returns a string
%   column with one line per field, like
%   "Options.Gain: 2 in the stored run, 3 now". It is empty when the structs
%   are equal under isequaln.

    arguments
        stored
        current
        name (1,1) string = ""
    end

    differences = strings(0, 1);
    if isequaln(stored, current)
        return
    end

    isStructPair = isstruct(stored) && isstruct(current) ...
        && isscalar(stored) && isscalar(current);
    if ~isStructPair
        differences = sprintf("%s: %s in the stored run, %s now", ...
            name, formatValue(stored), formatValue(current));
        return
    end

    fieldNames = union(string(fieldnames(stored)), string(fieldnames(current)), 'stable');
    for fieldName = reshape(fieldNames, 1, [])
        qualifiedName = join([name(name ~= ""), fieldName], ".");
        if ~isfield(stored, fieldName)
            line = sprintf("%s: missing in the stored run", qualifiedName);
        elseif ~isfield(current, fieldName)
            line = sprintf("%s: only in the stored run", qualifiedName);
        else
            line = imagestack.processing.internal.describeDifferences( ...
                stored.(fieldName), current.(fieldName), qualifiedName);
        end
        differences = [differences; line]; %#ok<AGROW>
    end
end

function text = formatValue(value)
    MAX_LENGTH = 80;
    text = string(jsonencode(value, ConvertInfAndNaN=false));
    if strlength(text) > MAX_LENGTH
        text = extractBefore(text, MAX_LENGTH) + "...";
    end
end
