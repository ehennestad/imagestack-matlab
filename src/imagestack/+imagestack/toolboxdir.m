function rootDir = toolboxdir()
    % TOOLBOXDIR Return the root directory of the toolbox
    %
    %   ROOT_DIR = TOOLBOXDIR() returns the root directory of the toolbox,
    %   which is the folder that holds Contents.m and the +imagestack
    %   namespace folder.
    %
    %   Example:
    %       rootDir = imagestack.toolboxdir()
    %
    %   See also imagestack.toolboxversion

    % Get the location of this function
    functionPath = mfilename('fullpath');
    
    % Get the namespace directory (+imagestack)
    namespaceDir = fileparts(functionPath);
    
    % Get the toolbox root directory (parent of namespace directory)
    rootDir = fileparts(namespaceDir);
end
