mdl = 'smart_house_sim';
if ~bdIsLoaded(mdl), open_system(mdl); end
SH_LIVE = 1;
set_param(mdl, 'StopTime', 'inf', 'EnablePacing', 'on', 'PacingRate', 1);
set_param(mdl, 'SimulationCommand', 'start');
disp('Live simulation running. Open web/dashboard.html and connect to see it.');
disp('When you stop, run:  SH_LIVE = 0; set_param(mdl,''StopTime'',''300'',''EnablePacing'',''off'')');
