function sizeYXCZT = stackSize(stack)
%stackSize Size of a stack as [height, width, channels, planes, timepoints].

    sizeYXCZT = [stack.ImageHeight, stack.ImageWidth, stack.NumChannels, ...
        stack.NumPlanes, stack.NumTimepoints];
end
