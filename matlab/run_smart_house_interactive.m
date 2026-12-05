mdl = 'smart_house_sim';
if ~bdIsLoaded(mdl), open_system(mdl); end
SH_LIVE = 2;
sh_keypad('reset');
set_param(mdl, 'StopTime', 'inf', 'EnablePacing', 'on', 'PacingRate', 1);
door_keypad(mdl);
set_param(mdl, 'SimulationCommand', 'start');
disp('Interactive simulation running. Use the Door keypad window; close it to stop.');
