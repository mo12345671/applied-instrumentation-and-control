function y = mqtt_bridge(t, live, v)
coder.extrinsic('sh_mqtt', 'sh_keypad');
persistent nextT
if isempty(nextT)
    nextT = 0;
end
y = 0;
if live > 0.5 && t >= nextT
    nextT = t + 0.5;
    if live > 1.5
        sh_keypad('state', v);
    else
        sh_mqtt('pub', v);
    end
end
end
