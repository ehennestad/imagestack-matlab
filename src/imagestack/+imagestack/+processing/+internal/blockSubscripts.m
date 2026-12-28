function subscripts = blockSubscripts(stack, timepoints, channels, planes)
%blockSubscripts Subscripts of a block of images in stack dimension order.
%
%   T, C and Z always get index vectors, not colons: MatlabArray replaces
%   its whole array, class included, when every subscript is a colon.

    dimensionOrder = stack.DimensionOrder;
    subscripts = repmat({':'}, 1, numel(dimensionOrder));

    letters = 'TCZ';
    indices = {timepoints, channels, planes};
    lengths = [stack.NumTimepoints, stack.NumChannels, stack.NumPlanes];
    for i = 1:numel(letters)
        if ~all(ismember(indices{i}, 1:lengths(i)))
            error('IMAGESTACK:IndexOutOfRange', ...
                'The %s indices must be integers from 1 to %d.', letters(i), lengths(i))
        end
        subscripts(dimensionOrder == letters(i)) = indices(i);
    end
end
