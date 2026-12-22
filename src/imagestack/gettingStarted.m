function gettingStarted()
    % GETTINGSTARTED Open the getting started guide for the toolbox
    %
    %   GETTINGSTARTED() opens the getting started guide for the toolbox.
    %
    %   Example:
    %       gettingStarted()
    %
    %   See also imagestack.toolboxdir, imagestack.toolboxversion

    % Display welcome message
    fprintf('Welcome to ImageStack!\n\n');
    fprintf('A class based data model representing image stacks in 5 dimensions\n\n');
    
    % Display version information
    fprintf('Version: %s\n', imagestack.toolboxversion());
    
    % Display directory information
    fprintf('Toolbox directory: %s\n\n', imagestack.toolboxdir());
    
    % Display available functions
    fprintf('Available functions:\n');
    fprintf('  - imagestack.toolboxdir\n');
    fprintf('  - imagestack.toolboxversion\n');
    fprintf('  - gettingStarted\n\n');
    
    % Display examples
    fprintf('Examples:\n');
    examplesDir = fullfile(imagestack.toolboxdir(), 'examples');
    if exist(examplesDir, 'dir')
        exampleFiles = dir(fullfile(examplesDir, '*.m'));
        if ~isempty(exampleFiles)
            for i = 1:length(exampleFiles)
                fprintf('  - %s\n', exampleFiles(i).name);
            end
        else
            fprintf('  No examples found.\n');
        end
    else
        fprintf('  Examples directory not found.\n');
    end
    
    % The docs folder and README.md are in the repository and are not part of
    % the packaged toolbox
    fprintf('\nDocumentation:\n');
    fprintf('  https://github.com/ehennestad/imagestack-matlab\n');
end
