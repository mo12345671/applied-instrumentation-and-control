function run_smart_house(mode)

if nargin < 1, mode = "all"; end
mode = lower(string(mode));
valid = ["all" "monitor" "demo" "keypad" "live" "check"];
if ~any(mode == valid)
    error('Use run_smart_house, or add one of: "monitor", "demo", "keypad", "live", "check".');
end

here = fileparts(mfilename('fullpath'));
cd(here);
addpath(fullfile(here, 'blocks'));
mdl = 'smart_house_sim';
sep = repmat('-', 1, 60);

fprintf('\n%s\n1/4  Checking the Simulink model\n', sep);
if needsRebuild(here, mdl)
    fprintf('     Block files changed, rebuilding (a few minutes, please wait)...\n');
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    build_smart_house_model;
else
    fprintf('     Model is up to date.\n');
end

fprintf('%s\n2/4  Running the 300 s test and the requirement checks\n', sep);
results = verify_smart_house();
nPass = sum(results.Pass);
nAll = height(results);
if mode ~= "all"
    close all force
end
if nPass < nAll
    fprintf(2, '     %d of %d checks passed. Failed:\n', nPass, nAll);
    disp(results(~results.Pass, :));
else
    fprintf('     All %d checks passed.\n', nAll);
end

fprintf('%s\n3/4  Saving pictures of the model\n', sep);
export_model_images;

fprintf('%s\n4/4  ', sep);
switch mode
    case "all"
        fprintf('Opening everything:\n');
        fprintf('     - result plots of the 33 checks (one window per subsystem)\n');
        fprintf('     - the Simulink model\n');
        fprintf('     - the live monitor for the real boards (enter the door PIN here)\n');
        fprintf('     - the model running in real time with the Door keypad\n');
        open_system(mdl);
        smart_house_monitor;
        pause(2);
        evalin('base', 'run_smart_house_interactive');
    case "check"
        fprintf('Done. Results in verification.csv, plots and model pictures in figures\\.\n');
    case "monitor"
        fprintf('Opening the live monitor. Power the boards and start the dashboard.\n');
        smart_house_monitor;
    case "demo"
        fprintf('Opening the live monitor and starting the 5 minute simulator.\n');
        fprintf('     Set the dashboard switch to Live hardware to watch it there too.\n');
        smart_house_monitor;
        pause(3);
        smart_house_simulator(300);
    case "keypad"
        fprintf('Starting the model with the Door keypad (default PIN 1234).\n');
        evalin('base', 'run_smart_house_interactive');
    case "live"
        fprintf('Starting the model live on HiveMQ. Press Stop in Simulink to end.\n');
        fprintf('     Don''t use this while the real boards are on: both would publish.\n');
        evalin('base', 'run_smart_house_live');
end
fprintf('%s\n', sep);
end

function tf = needsRebuild(here, mdl)
slx = dir(fullfile(here, [mdl '.slx']));
if isempty(slx), tf = true; return, end
src = [dir(fullfile(here, 'blocks', '*.m')); dir(fullfile(here, 'build_smart_house_model.m'))];
tf = any([src.datenum] > slx.datenum);
end
