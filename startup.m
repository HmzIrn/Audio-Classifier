function startup
%STARTUP  Add the project code folders to the MATLAB path.
%
%   Run this once per MATLAB session from the project root:
%       startup
%
%   Only code folders are added. We deliberately do NOT use
%   addpath(genpath(pwd)): that would also add data/raw and data/processed,
%   which contain thousands of files and make every MATLAB command slower.

root = fileparts(mfilename('fullpath'));
addpath(root);                                  % config.m
addpath(genpath(fullfile(root, 'src')));        % reusable functions
addpath(genpath(fullfile(root, 'scripts')));    % s01..s05
addpath(genpath(fullfile(root, 'tests')));      % tests and helpers
addpath(fullfile(root, 'demo'));                % classify_audio.m
addpath(genpath(fullfile(root, 'deploy', 'matlab')));  % AZ3166 deployment scripts
end
