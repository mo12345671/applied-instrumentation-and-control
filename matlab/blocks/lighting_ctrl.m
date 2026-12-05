function [lamp, occupied] = lighting_ctrl(light, ir, mode, dim)
persistent tnow lastMotion lampOn integ lowSince
dt = 0.1; timeout = 30; target = 60; dark = 35; Kp = 0.8; Ki = 0.6;
if isempty(tnow)
    tnow = 0; lastMotion = -1e9; lampOn = false; integ = 0; lowSince = -1;
end
tnow = tnow + dt;
if ir > 0.5, lastMotion = tnow; end
occ = (tnow - lastMotion) < timeout;

lamp = 0;
if mode == 1
    lampOn = true; lamp = 100;
elseif mode == 2
    lampOn = false;
elseif mode == 3
    lampOn = dim > 0; lamp = dim;
else
    if ~occ
        lampOn = false; integ = 0;
    elseif ~lampOn && light < dark
        lampOn = true; integ = 30; lowSince = -1;
    end
    if lampOn
        e = target - light;
        integ = min(max(integ + Ki*e*dt, 0), 100);
        lamp = min(max(Kp*e + integ, 0), 100);
        if lamp <= 2
            if lowSince < 0, lowSince = tnow; end
            if tnow - lowSince > 20
                lampOn = false; lamp = 0;
            end
        else
            lowSince = -1;
        end
    end
end
occupied = double(occ);
end
