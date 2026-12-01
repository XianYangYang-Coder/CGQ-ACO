function result = run_demo()
%RUN_DEMO Run the complete CGQ-ACO method on one reproducible example map.
root = fileparts(mfilename('fullpath'));
originalPath = path();
restorePath = onCleanup(@() path(originalPath)); %#ok<NASGU>
addpath(root);

outputDir = fullfile(root, 'output', 'demo');
if ~isfolder(outputDir)
    mkdir(outputDir);
end
originalDir = pwd;
restoreDir = onCleanup(@() cd(originalDir)); %#ok<NASGU>
cd(outputDir);

result = run_qaco_vs_original_multimap('smoke', 1, 20260805, ...
    'confidence', 'random', 0.75, [], 0.15, 0, 0, true, 1.25, ...
    'record_only');
end
