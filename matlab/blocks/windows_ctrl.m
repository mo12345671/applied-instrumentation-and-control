function [motor, blindsCmd, raining, vent, state] = windows_ctrl(atClosed, T, light, rainRaw, stage, armed)
persistent ws moveT tnow rain ventOpen glare
dt = 0.1; moveTimeout = 8; openTime = 5.2;
if isempty(ws)
    ws = 0; moveT = 0; tnow = 0; rain = false; ventOpen = false; glare = false;
end
tnow = tnow + dt;

if ~rain && rainRaw < 2000, rain = true; end
if rain && rainRaw > 2400, rain = false; end

moving = tnow - moveT;
if ws == 3 && moving >= openTime - 1e-9
    ws = 2;
elseif ws == 4 && atClosed
    ws = 1;
elseif ws == 4 && moving > moveTimeout
    ws = 6;
elseif ws == 0 && atClosed
    ws = 1;
elseif ws == 1 && ~atClosed
    ws = 0;
end

want = -1;
if stage >= 2
    want = 1;
elseif rain
    want = 0;
elseif T >= 30 && armed < 0.5
    ventOpen = true; want = 1;
elseif ventOpen && T <= 28
    ventOpen = false; want = 0;
end
if ws == 6 && ~(want == 1 && stage >= 2)
    want = -1;
end
if want == 1 && ws ~= 2 && ws ~= 3
    ws = 3; moveT = tnow;
end
if want == 0 && ws ~= 1 && ws ~= 4 && ~atClosed
    ws = 4; moveT = tnow;
end
motor = double(ws == 3) - double(ws == 4);

if stage >= 2
    blindsCmd = 0;
else
    if ~glare && light > 80, glare = true; end
    if glare && light < 60, glare = false; end
    blindsCmd = 0;
    if glare
        blindsCmd = 70;
        if T > 27
            blindsCmd = 100;
        end
    end
end
raining = double(rain);
vent = double(ventOpen);
state = ws;
end
