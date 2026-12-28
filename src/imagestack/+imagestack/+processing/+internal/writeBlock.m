function writeBlock(stack, data, timepoints, channels, planes)
%writeBlock Write a 5-D array in the order YXCZT to images of a stack.
%
%   The size and class of data must match the images. The caller checks
%   them.

    subscripts = imagestack.processing.internal.blockSubscripts( ...
        stack, timepoints, channels, planes);
    permutation = imagestack.processing.internal.canonicalPermutation(stack.DimensionOrder);
    stack.Data(subscripts{:}) = ipermute(data, permutation);
end
