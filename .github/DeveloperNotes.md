# Developer Notes

This document provides guidance for developing and maintaining the ImageStack toolbox.

## 📁 Project Structure

```
imagestack-matlab/
├── startup.m                                      # Adds the toolbox to the path for a session
├── src/imagestack/                                # Main toolbox source code
│   ├── +imagestack/                               # MATLAB package namespace
│   ├── resources/indexing/                        # ImageStackData base class per MATLAB release
│   ├── Contents.m                                 # Toolbox contents listing
│   └── gettingStarted.m                           # Getting started guide
├── tests/                                         # Unit tests and test utilities
│   ├── +imagestack/                               # Namespace for unit tests and test utilites
├── tools/                                         # Development and build tools
│   ├── +imagestacktools/                          # Toolbox utilities
│   ├── tasks/                                     # Functions that package and test the toolbox
│   └── MLToolboxInfo.json                         # Toolbox metadata
└── docs/                                          # Documentation
    ├── buildDocs.m                                # Documentation builder
    ├── README.md                                  # Documentation guide
    └── STYLE_GUIDE.md                             # Coding style guide
```

## 🚀 Development Workflow

### 1. Setting Up Development Environment

Run `startup.m` from the repository root once per MATLAB session. It adds `src/imagestack` to the path, and the folder in `src/imagestack/resources/indexing` that defines `imagestack.data.abstract.ImageStackData` for the running release: `modern` (inherits `matlab.mixin.indexing.RedefinesParen`) on R2021b and later, `legacy` (overloads `subsref` and `subsasgn`) before R2021b.

`addpath(genpath('src/imagestack'))` is not enough. `genpath` skips folders named `resources`, and no stack data backend can be constructed without `ImageStackData`.

```matlab
% Add the toolbox to your MATLAB path
run('path/to/imagestack-matlab/startup.m')

% Verify installation
imagestack.toolboxversion()
```

MATLAB also runs `startup.m` when it starts with the repository root as the current folder. In that case it runs this file instead of your own `startup.m`.

### 2. Writing Functions

**Location**: Place your main functions in `src/imagestack/+imagestack/`

**Naming Convention**: Use camelCase for function names and PascalCase for class names

**Function Template**:
```matlab
function output = myFunction(input, options)
% MYFUNCTION Brief description of what the function does
%
% Syntax:
%   output = imagestack.myFunction(input)
%   output = imagestack.myFunction(input, options)
%
% Description:
%   Detailed description of the function's purpose and behavior.
%
% Input Arguments:
%   input - Description of input parameter
%       Type: double | logical | char
%       Size: [m,n] | scalar | vector
%
%   options - Optional parameters (optional)
%       Type: struct
%       Fields:
%         - field1: Description (default: value)
%         - field2: Description (default: value)
%
% Output Arguments:
%   output - Description of output
%       Type: double | logical | char
%       Size: [m,n] | scalar | vector
%
% Examples:
%   % Basic usage
%   result = imagestack.myFunction(data);
%
%   % With options
%   opts.field1 = value;
%   result = imagestack.myFunction(data, opts);
%
% See also: RELATEDFUNCTION1, RELATEDFUNCTION2
%
% ImageStack
% Copyright (c) Eivind Hennestad, University of Oslo

arguments
    input {mustBeNumeric}
    options.field1 (1,1) double = 1
    options.field2 (1,1) logical = false
end

% Function implementation here
output = processInput(input, options);

end
```

### 3. Writing Tests

**Location**: Place tests in `tests/` directory

**Test Template**:
```matlab
function tests = testMyFunction
% TESTMYFUNCTION Unit tests for myFunction
%
% Run tests:
%   runtests('testMyFunction')
%   results = runtests('testMyFunction')

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% Setup for the entire test suite
run(fullfile(fileparts(mfilename('fullpath')), '..', 'startup.m'));
end

function setup(testCase)
% Setup for each test
testCase.TestData.sampleData = rand(10, 5);
end

function testBasicFunctionality(testCase)
% Test basic functionality
input = testCase.TestData.sampleData;
result = imagestack.myFunction(input);
verifySize(testCase, result, size(input));
end

function testWithOptions(testCase)
% Test with optional parameters
input = testCase.TestData.sampleData;
options.field1 = 2;
result = imagestack.myFunction(input, options);
verifyClass(testCase, result, 'double');
end

function testErrorHandling(testCase)
% Test error conditions
verifyError(testCase, @() imagestack.myFunction('invalid'), ...
    'MATLAB:validators:mustBeNumeric');
end
```

### 4. Running Tests

```matlab
% Run all tests
runtests('tests')

% Run specific test file
runtests('tests/testMyFunction')

% Run with coverage
import matlab.unittest.TestRunner
import matlab.unittest.plugins.CodeCoveragePlugin
import matlab.unittest.plugins.codecoverage.CoverageReport

suite = testsuite('tests');
runner = TestRunner.withTextOutput;
runner.addPlugin(CodeCoveragePlugin.forFolder('src'));
results = runner.run(suite);
```

### 5. Building Documentation
Todo

### 6. Packaging the Toolbox

**Requirements**: MATLAB R2023a or later for toolbox packaging

```matlab
addpath(genpath("tools"))

% MatBox does the packaging
imagestacktools.installMatBox()

% Package the toolbox
packageToolbox()
```

An installed toolbox (`.mltbx`) does not run `startup.m`. Its path is fixed when it is packaged: `tools/tasks/packageToolbox.m` puts the folders listed by `imagestacktools.listPackagePathFolders` on the path of the package: those `genpath` returns for `src`, and the `modern` folder. The package therefore needs R2021b or later.

## 📝 Coding Standards

### Documentation Standards

- **Function Headers**: Use the template above with complete argument descriptions
- **Comments**: Explain complex algorithms and non-obvious code
- **Examples**: Provide practical usage examples in function headers
- **See Also**: Reference related functions

### Code Style

- **Indentation**: 4 spaces (no tabs)
- **Line Length**: Maximum 80 characters
- **Variable Names**: Use descriptive camelCase names
- **Constants**: Use UPPER_CASE for constants
- **Function Names**: Use camelCase, start with lowercase letter

### Error Handling

```matlab
% Use arguments blocks for input validation
arguments
    input {mustBeNumeric, mustBeFinite}
    options.tolerance (1,1) double {mustBePositive} = 1e-6
end

% Provide meaningful error messages
if size(input, 2) ~= 3
    error('IMAGESTACK:invalidInput', ...
        'Input must have exactly 3 columns, got %d', size(input, 2));
end
```

## 🔧 Development Tools

### Useful MATLAB Commands

```matlab
% Check code quality
checkcode('src/imagestack/')

% Profile performance
profile on
imagestack.myFunction(data);
profile viewer

% Dependency analysis
[fList, pList] = matlab.codetools.requiredFilesAndProducts('src/imagestack');
```

### Git Workflow

```bash
# Create feature branch
git checkout -b feature/new-functionality

# Make changes and commit
git add .
git commit -m "Add new functionality for X"

# Push and create pull request
git push origin feature/new-functionality
```

## ⚠️ Important Notes

- **MATLAB Version Compatibility**: Toolbox packaging using [MatBox](https://github.com/ehennestad/MatBox) requires R2023a+.

- **Path Management**: Always use relative paths and the `imagestacktools.projectdir()` function
- **Testing**: Run tests before committing changes
- **Documentation**: Update documentation when adding new features
- **Versioning**: Follow semantic versioning (MAJOR.MINOR.PATCH)

## 🐛 Troubleshooting

### Common Issues

1. **Path Problems**: Ensure the toolbox is properly added to MATLAB path
2. **Test Failures**: Check that all dependencies are available
3. **Packaging Errors**: Verify MATLAB version and toolbox metadata
4. **Performance Issues**: Use MATLAB Profiler to identify bottlenecks

### Getting Help

- Check existing issues in the repository
- Review the documentation in `docs/`
- Consult the MATLAB documentation
- Contact the maintainers: eivihe@uio.no
