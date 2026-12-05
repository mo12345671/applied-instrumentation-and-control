function [stage, valveClosed, alarm] = fire_ctrl(gas, flame, reset)
persistent st
warnTh = 1500; alarmTh = 2500; hyst = 150;
if isempty(st)
    st = 0;
end
if st < 2
    if flame > 0.5 || gas >= alarmTh
        st = 2;
    elseif gas >= warnTh
        st = 1;
    elseif st == 1 && gas < warnTh - hyst
        st = 0;
    end
end
if reset > 0.5 && st == 2 && flame < 0.5 && gas < warnTh - hyst
    st = 0;
end
stage = st;
valveClosed = double(st == 2);
alarm = double(st == 2);
end
