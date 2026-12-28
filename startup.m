function startup()
%STARTUP Add ImageStack to the search path for this MATLAB session.
%
%   Run this file from a clone of the repository before using ImageStack.
%   It adds src/imagestack.

    addpath(fullfile(fileparts(mfilename("fullpath")), "src", "imagestack"))
end
