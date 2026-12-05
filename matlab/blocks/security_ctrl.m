function [locked, armed, intrusion, lockout, alarm, failCount] = security_ctrl(rfid, pin, door, winC, winPos, irHall, armCmd, fireStage)
persistent L A I fails lockT alarmT unlockT used closedT tnow prevStage
dt = 0.1;
if isempty(L)
    L = true; A = false; I = false; fails = 0; lockT = 0; alarmT = 0;
    unlockT = 0; used = false; closedT = -1; tnow = 0; prevStage = 0;
end
tnow = tnow + dt;
inLock = tnow < lockT;
windowOpen = winC > 0.5 || winPos > 2;

if rfid > 0 || pin > 0 || armCmd == 2 || armCmd == 3
    if ~inLock
        ok = (rfid == 1) || (pin == 1) || (armCmd == 2);
        if ok
            fails = 0;
            if A
                A = false; I = false;
            end
            if rfid == 1 || pin == 1
                L = false; unlockT = tnow; used = false; closedT = -1;
            end
        else
            fails = fails + 1;
            if fails >= 3
                fails = 0; lockT = tnow + 30; alarmT = tnow + 10;
            end
        end
    end
end
if armCmd == 1 && door < 0.5 && ~windowOpen
    A = true; I = false; L = true;
end
if armCmd == 4 && fireStage < 2
    L = true;
end

if prevStage >= 2 && fireStage < 2
    unlockT = tnow; used = false; closedT = -1;
end
if ~L && fireStage < 2
    if door > 0.5
        used = true; closedT = -1;
    elseif used
        if closedT < 0, closedT = tnow; end
        if tnow - closedT >= 5, L = true; end
    elseif tnow - unlockT >= 10
        L = true;
    end
end
if fireStage >= 2
    L = false;
end
prevStage = fireStage;

if A && ~I && fireStage < 2 && (door > 0.5 || windowOpen || irHall > 0.5)
    I = true;
end

locked = double(L);
armed = double(A);
intrusion = double(I);
lockout = max(lockT - tnow, 0);
alarm = double(I || tnow < alarmT);
failCount = fails;
end
