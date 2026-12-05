function out = sh_mqtt(action, v)

persistent mq prev
global SH_CMD
out = [];
if nargin < 1, action = 'get'; end

if strcmp(action, 'close')
    if ~isempty(mq)
        try
            write(mq, "smart-home/node/esp32/status", "offline", Retain=true);
            write(mq, "smart-home/node/uno/status", "offline", Retain=true);
        catch
        end
    end
    mq = []; prev = [];
    return
end

if isempty(mq)
    mq = openClient();
    SH_CMD = [-1 -1 50 0 0 0];
    prev = [];
end

switch action
    case 'get'
        out = SH_CMD;
        SH_CMD(4:6) = 0;
    case 'pub'
        v = double(v(:))';
        publishAll(mq, v);
        prev = logChanges(mq, v, prev);
end
end

function mq = openClient()
pass = broker_password();
here = fileparts(mfilename("fullpath"));
mq = mqttclient("ssl://bec6ab8cfb77443592137ec773768be3.s1.eu.hivemq.cloud", Port=8883, ...
    ClientID="simulink-" + string(randi(1e6)), Username="control", Password=pass, ...
    CARootCertificate=fullfile(here, "isrgrootx1.pem"));
subscribe(mq, "smart-home/+/cmd", Callback=@onCmd);
write(mq, "smart-home/node/esp32/status", "online", Retain=true);
write(mq, "smart-home/node/uno/status", "online", Retain=true);
fprintf('Simulink live mode connected to HiveMQ\n');
end

function onCmd(topic, msg)
global SH_CMD
try
    d = jsondecode(char(msg));
catch
    return
end
if ~isfield(d, 'cmd'), return, end
c = d.cmd;
switch char(topic)
    case 'smart-home/climate/cmd'
        if strcmp(c, 'setpoint'), SH_CMD(1) = d.value; end
    case 'smart-home/lighting/cmd'
        if strcmp(c, 'mode')
            SH_CMD(2) = find(strcmp(d.mode, {'auto', 'on', 'off', 'dim'})) - 1;
            if isfield(d, 'level'), SH_CMD(3) = d.level; end
        end
    case 'smart-home/security/cmd'
        switch c
            case 'unlock',       SH_CMD(4) = 1;
            case 'pin_rejected', SH_CMD(4) = 2;
            case 'arm',          SH_CMD(5) = 1;
            case 'disarm',       SH_CMD(5) = 2;
            case 'lock',         SH_CMD(5) = 4;
        end
    case 'smart-home/fire/cmd'
        if strcmp(c, 'reset'), SH_CMD(6) = 1; end
end
end

function publishAll(mq, v)
modes = ["auto" "on" "off" "dim"];
pub(mq, "climate/telemetry", struct("temp_c", round(v(1), 1), "humidity", round(v(2), 1), ...
    "setpoint", v(3), "fan_pct", round(v(4)), "fan_mode", pick(v(29) > 0.5, "exhaust", "auto"), "heater_pct", round(v(5)), ...
    "over_temp", v(6) > 0.5, "sensor_fault", false));
pub(mq, "lighting/telemetry", struct("light_pct", round(v(7), 1), "occupied", v(9) > 0.5, ...
    "lamp_on", v(8) > 0, "lamp_pct", round(v(8)), "mode", modes(min(max(round(v(10)), 0), 3) + 1), ...
    "target", 60, "timeout_s", 30));
pub(mq, "security/telemetry", struct("armed", v(12) > 0.5, "locked", v(11) > 0.5, ...
    "door", pick(v(23) > 0.5, "open", "closed"), "window", pick(v(19) > 2, "open", "closed"), ...
    "ir", v(24) > 0.5, "fail_count", v(15), "lockout_s", ceil(v(14)), ...
    "intrusion", v(13) > 0.5, "last_entry", "simulink"));
pub(mq, "fire/telemetry", struct("gas_raw", round(v(16)), "gas_pct", round(v(16)/40.95, 1), ...
    "flame", v(18) > 0.5, "stage", v(17), "valve", pick(v(17) == 2, "closed", "open"), ...
    "exhaust", v(29) > 0.5, ...
    "sensor", "MQ-135", "warmup", false, "warn_th", 1500, "alarm_th", 2500));
names = ["unknown" "closed" "open" "opening" "closing" "stopped" "fault"];
w = names(min(max(round(v(27)), 0), 6) + 1);
pub(mq, "windows/telemetry", struct("window", w, "window_confirmed", v(27) == 1 || v(27) == 2, "window_mode", "auto", ...
    "blinds_pct", round(v(20)), "blinds_mode", "auto", "raining", v(21) > 0.5, ...
    "rain_raw", round(v(25)), "vent_open", v(22) > 0.5, "fire_evac", v(17) == 2));
end

function prev = logChanges(mq, v, prev)
if ~isempty(prev)
    if prev(11) > 0.5 && v(11) < 0.5, ev(mq, "entry"); end
    if prev(11) < 0.5 && v(11) > 0.5, ev(mq, "auto_relock"); end
    if prev(12) < 0.5 && v(12) > 0.5, ev(mq, "armed"); end
    if prev(12) > 0.5 && v(12) < 0.5, ev(mq, "disarmed"); end
    if prev(13) < 0.5 && v(13) > 0.5, ev(mq, "intrusion"); end
    if prev(14) <= 0 && v(14) > 0, ev(mq, "lockout"); end
    if v(15) > prev(15), ev(mq, "failed_attempt"); end
    if prev(17) ~= 1 && v(17) == 1, ev(mq, "gas_warning"); end
    if prev(17) ~= 2 && v(17) == 2, ev(mq, "fire_alarm"); end
    if prev(17) == 2 && v(17) == 0, ev(mq, "fire_reset"); end
end
prev = v;
end

function pub(mq, sub, s)
write(mq, "smart-home/" + sub, jsonencode(s), Retain=true);
end

function ev(mq, name)
write(mq, "smart-home/security/log", jsonencode(struct("event", name, "source", "simulink")));
end

function r = pick(c, a, b)
if c, r = a; else, r = b; end
end
