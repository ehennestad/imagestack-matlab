function data = readBlock(stack, timepoints, channels, planes)
%readBlock Read images of a stack as a 5-D array in the order YXCZT.
%
%   CurrentChannel and CurrentPlane of the stack are not used or changed, so
%   a viewer that shares the stack does not affect the result.

    subscripts = imagestack.processing.internal.blockSubscripts( ...
        stack, timepoints, channels, planes);
    permutation = imagestack.processing.internal.canonicalPermutation(stack.DimensionOrder);
    data = permute(stack.Data(subscripts{:}), permutation);
end
