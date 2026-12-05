function buzz = buzzer(t, fireStage, secAlarm, intrusion, overTemp)
ms = round(t * 1000);
buzz = 0;
if fireStage >= 2
    buzz = double(mod(floor(ms / 200), 2) == 1);
elseif intrusion > 0.5
    buzz = double(mod(floor(ms / 500), 2) == 1);
elseif secAlarm > 0.5
    buzz = double(mod(floor(ms / 300), 2) == 1);
elseif overTemp > 0.5
    buzz = double(mod(ms, 1500) < 300);
elseif fireStage >= 1
    buzz = double(mod(ms, 2000) < 100);
end
end
