function smart_house_simulator(durationSec)

if nargin < 1, durationSec = 600; end
host = "bec6ab8cfb77443592137ec773768be3.s1.eu.hivemq.cloud";
pass = broker_password();
here = fileparts(mfilename("fullpath"));

mq = mqttclient("ssl://" + host, Port=8883, ClientID="sim-" + string(randi(1e6)), ...
    Username="control", Password=pass, CARootCertificate=fullfile(here, "isrgrootx1.pem"));
fprintf("Simulator connected. Running for %d s, press Ctrl+C to stop.\n", durationSec);

s.temp = 23; s.hum = 50; s.setpoint = 25; s.fan = 0; s.fanC = 0; s.heater = 0;
s.light = 30; s.lamp = 0; s.occupied = false; s.lightMode = "auto"; s.dim = 50;
s.armed = false; s.locked = true; s.door = "closed"; s.fail = 0; s.lastEntry = "-";
s.unlockT = -1; s.lockoutT = -1; s.pending = false; nextScan = 10;
TEST_CARD = "5A3C91E7";
s.gas = 700; s.flame = false; s.stage = 0;
s.window = "closed"; s.blinds = 0; s.raining = false;

subscribe(mq, "smart-home/+/cmd", Callback=@onCmd);
subscribe(mq, "smart-home/security/rfid/result", Callback=@onResult);
pubStatus("online");

t0 = tic; k = 0;
cleanup = onCleanup(@() pubStatus("offline"));
while toc(t0) < durationSec
    t = toc(t0); k = k + 1;

    ambient = 27 + 2*sin(2*pi*t/600);
    s.temp = s.temp + 0.02*(ambient - s.temp) - 0.004*s.fan + 0.003*s.heater + 0.03*randn;
    err = s.temp - s.setpoint;
    if err > 0.5, s.fanC = min(100, 35 + 15*err); elseif err < -0.5, s.fanC = 0; end
    s.fan = s.fanC;
    if err < -1, s.heater = min(100, -40*err); elseif err > -0.2, s.heater = 0; end
    s.hum = 50 + 5*sin(2*pi*t/300) + randn*0.5;
    if s.stage >= 1, s.fan = 100; s.heater = 0; end

    s.light = max(0, 45 + 35*sin(2*pi*t/240) + randn*2);
    s.occupied = t > 20 && t < 200;
    switch s.lightMode
        case "on",  s.lamp = 100;
        case "off", s.lamp = 0;
        case "dim", s.lamp = s.dim;
        otherwise
            if s.occupied, s.lamp = min(100, max(0, 0.8*(60 - s.light) + 30)); else, s.lamp = 0; end
    end

    if t >= nextScan
        nextScan = nextScan + 45;
        if t < s.lockoutT
            logEvent("rejected_lockout", "rfid", "");
        else
            sendFrame(hex2dec(TEST_CARD));
            s.pending = true;
        end
    end
    if ~s.locked && s.unlockT >= 0 && s.stage < 2
        if t > s.unlockT + 2 && t < s.unlockT + 6, s.door = "open"; else, s.door = "closed"; end
        if t > s.unlockT + 11
            s.locked = true; s.unlockT = -1; logEvent("auto_relock", "node", "");
        end
    end

    if t > 60 && t < 110, s.gas = min(3200, s.gas + 60 + 20*randn);
    else, s.gas = max(700, s.gas - 80 - 40*(s.fan/100)) + 15*randn; end
    s.flame = t > 80 && t < 95;
    prev = s.stage;
    if s.stage < 2
        if s.flame || s.gas >= 2500, s.stage = 2; elseif s.gas >= 1500, s.stage = 1; elseif s.gas < 1350, s.stage = 0; end
    end
    if s.stage ~= prev
        if s.stage == 2, logEvent("fire_alarm", "node", "gas " + round(s.gas)); s.locked = false; end
        if s.stage == 1, logEvent("gas_warning", "node", string(round(s.gas))); end
    end

    s.raining = t > 150 && t < 180;
    if s.stage == 2, s.window = "open"; s.blinds = 0;
    elseif s.raining, s.window = "closed";
    elseif s.temp >= 30 && ~s.armed, s.window = "open";
    end
    if s.stage < 2 && s.light > 80, s.blinds = 70; elseif s.stage < 2 && s.light < 60, s.blinds = 0; end

    pub("climate/telemetry", struct("temp_c", round(s.temp,1), "humidity", round(s.hum,1), ...
        "setpoint", s.setpoint, "fan_pct", round(s.fan), "fan_mode", ternary(s.stage >= 1, "exhaust", "auto"), ...
        "heater_pct", round(s.heater), "over_temp", s.temp >= 40, "sensor_fault", false));
    pub("lighting/telemetry", struct("light_pct", round(s.light,1), "occupied", s.occupied, ...
        "lamp_on", s.lamp > 0, "lamp_pct", round(s.lamp), "mode", s.lightMode, "target", 60, "timeout_s", 60));
    pub("security/telemetry", struct("armed", s.armed, "locked", s.locked, "door", s.door, ...
        "window", s.window, "ir", s.occupied, "fail_count", s.fail, "lockout_s", max(0, ceil(s.lockoutT - toc(t0))), ...
        "intrusion", false, "last_entry", s.lastEntry));
    pub("fire/telemetry", struct("gas_raw", round(s.gas), "gas_pct", round(s.gas/40.95,1), ...
        "flame", s.flame, "stage", s.stage, "valve", ternary(s.stage==2,"closed","open"), ...
        "exhaust", s.stage >= 1, "sensor", "MQ-135", "warmup", false, "warn_th", 1500, "alarm_th", 2500));
    pub("windows/telemetry", struct("window", s.window, "window_mode", "auto", "blinds_pct", s.blinds, ...
        "blinds_mode", "auto", "raining", s.raining, "rain_raw", ternary(s.raining,1500,3900), ...
        "vent_open", s.temp >= 30, "fire_evac", s.stage == 2));
    if mod(k, 10) == 0, fprintf("t=%3.0f s  T=%.1f°C  gas=%4.0f  stage=%d\n", t, s.temp, s.gas, s.stage); end
    pause(1);
end

    function pub(sub, data)
        write(mq, "smart-home/" + sub, jsonencode(data), Retain=true);
    end
    function pubStatus(v)
        try
            write(mq, "smart-home/node/esp32/status", v, Retain=true);
            write(mq, "smart-home/node/uno/status", v, Retain=true);
        catch
        end
    end
    function logEvent(ev, src, det)
        write(mq, "smart-home/security/log", jsonencode(struct("event", ev, "source", src, "detail", det)));
    end
    function onResult(~, msg)
        try, d = jsondecode(char(msg)); catch, return, end
        if ~s.pending, return, end
        s.pending = false;
        if d.granted, grant("rfid"); else, failed("rfid", "card " + string(d.uid) + " rejected by MATLAB"); end
    end
    function grant(src)
        if toc(t0) < s.lockoutT, logEvent("rejected_lockout", src, ""); return, end
        s.locked = false; s.unlockT = toc(t0); s.fail = 0; s.lastEntry = src;
        if s.armed, s.armed = false; logEvent("disarmed", src, ""); end
        logEvent("entry", src, "");
    end
    function failed(src, why)
        if toc(t0) < s.lockoutT, logEvent("rejected_lockout", src, ""); return, end
        s.fail = s.fail + 1; logEvent("failed_attempt", src, why);
        if s.fail >= 3
            s.fail = 0; s.lockoutT = toc(t0) + 30; logEvent("lockout", src, "30 s");
        end
    end
    function sendFrame(uid)
        b = bitget(uint32(uid), 32:-1:1);
        f = [mod(sum(b(1:16)), 2), double(b), 1 - mod(sum(b(17:32)), 2)];
        write(mq, "smart-home/security/rfid/bits", "S");
        for v = f, write(mq, "smart-home/security/rfid/bits", string(v)); end
        write(mq, "smart-home/security/rfid/bits", "E");
        fprintf("Test card %s sent as %s\n", dec2hex(uid, 8), char(f + '0'));
    end
    function onCmd(topic, msg)
        try, d = jsondecode(char(msg)); catch, return, end
        src = "remote"; if isfield(d, "source"), src = d.source; end
        switch string(topic)
            case "smart-home/climate/cmd"
                if d.cmd == "setpoint", s.setpoint = d.value; end
            case "smart-home/security/cmd"
                switch d.cmd
                    case "unlock",       grant(src);
                    case "pin_rejected", failed(src, "wrong PIN");
                    case "lock",   s.locked = true;  logEvent("locked", src, "");
                    case "arm",    s.armed = true;   s.locked = true; logEvent("armed", src, "");
                    case "disarm", s.armed = false;  s.fail = 0; logEvent("disarmed", src, "");
                end
            case "smart-home/lighting/cmd"
                if d.cmd == "mode", s.lightMode = string(d.mode); if isfield(d,"level"), s.dim = d.level; end, end
            case "smart-home/windows/cmd"
                if d.cmd == "open", s.window = "open"; elseif d.cmd == "close", s.window = "closed";
                elseif d.cmd == "blinds", s.blinds = d.pct; end
            case "smart-home/fire/cmd"
                if s.stage == 2 && ~s.flame && s.gas < 1350, s.stage = 0; logEvent("fire_reset", src, "");
                elseif s.stage == 2, logEvent("fire_reset_refused", src, "readings not safe yet"); end
        end
    end
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
