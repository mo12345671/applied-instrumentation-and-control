function [fan, heater, overTemp, exhaust] = climate_ctrl(T, sp, fireStage)
persistent fanOn heatOn ot
if isempty(fanOn)
    fanOn = false; heatOn = false; ot = false;
end
err = T - sp;

if ~ot && T >= 40, ot = true; end
if ot && T <= 37, ot = false; end

if ~fanOn && err > 0.5, fanOn = true; end
if fanOn && err < -0.5, fanOn = false; end
if fanOn
    fan = min(max(35 + 15*err, 35), 100);
else
    fan = 0;
end

if ~heatOn && err < -1, heatOn = true; end
if heatOn && err > -0.2, heatOn = false; end
if heatOn
    heater = min(max(-40*err, 20), 100);
else
    heater = 0;
end

if ot
    heater = 0;
    fan = 100;
end
overTemp = double(ot);
exhaust = double(fireStage >= 1);
if exhaust
    fan = 100;
    heater = 0;
end
end
