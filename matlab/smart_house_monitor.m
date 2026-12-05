function smart_house_monitor()

host = "bec6ab8cfb77443592137ec773768be3.s1.eu.hivemq.cloud";
user = "control";
pass = broker_password();
if pass == ""
    pass = string(inputdlg("HiveMQ password for user 'control':", "Broker login"));
    if isempty(pass) || pass == "", return, end
end
here = fileparts(mfilename("fullpath"));
ca = fullfile(here, "isrgrootx1.pem");
cfgFile = fullfile(here, "access_config.json");
cfg = loadConfig(cfgFile);
enrollNext = false;

mq = mqttclient("ssl://" + host, Port=8883, ClientID="matlab-" + string(randi(1e6)), ...
    Username=user, Password=pass, CARootCertificate=ca, KeepAliveDuration=seconds(30));
fprintf("Connected to %s\n", host);
write(mq, "smart-home/node/matlab/status", "online", Retain=true);

winSec = 300;
t0 = datetime("now");
clim  = table('Size',[0 6],'VariableTypes',repmat("double",1,6), ...
        'VariableNames',["t","temp","hum","setpoint","fan","heater"]);
light = table('Size',[0 4],'VariableTypes',repmat("double",1,4), ...
        'VariableNames',["t","light","lamp","occupied"]);
fire  = table('Size',[0 4],'VariableTypes',repmat("double",1,4), ...
        'VariableNames',["t","gas","stage","flame"]);
wins  = table('Size',[0 3],'VariableTypes',repmat("double",1,3), ...
        'VariableNames',["t","blinds","window_open"]);
state = struct("security", struct(), "nodes", struct("esp32","?","uno","?","matlab","online"), ...
    "rfidFrame", "", "rfidResult", "no card scanned yet", "pinResult", "");
rfidBuf = '';
collecting = false;
logFile = fullfile(here, "security_log_" + string(datetime("now","Format","yyyyMMdd_HHmmss")) + ".csv");
fid = fopen(logFile, "w");
fprintf(fid, "time,event,source,detail\n");

fig = uifigure("Name","Smart house monitor (ER2100)","Position",[60 60 1280 760]);
fig.CloseRequestFcn = @onClose;
g = uigridlayout(fig, [3 3]);
g.RowHeight = {"1x","1x","1x"};
g.ColumnWidth = {"1x","1x",300};

axT = uiaxes(g); axT.Layout.Row = 1; axT.Layout.Column = 1;
title(axT,"Climate"); ylabel(axT,"°C / %"); grid(axT,"on"); hold(axT,"on");
hT  = plot(axT, NaN, NaN, "LineWidth",1.6);
hSP = plot(axT, NaN, NaN, "--", "LineWidth",1.2);
yyaxis(axT,"right"); hFan = stairs(axT, NaN, NaN); ylim(axT,[0 105]); ylabel(axT,"Fan %");
legend(axT,["Temperature","Setpoint","Fan"],"Location","northwest");

axL = uiaxes(g); axL.Layout.Row = 1; axL.Layout.Column = 2;
title(axL,"Lighting (closed loop)"); ylabel(axL,"%"); grid(axL,"on"); hold(axL,"on");
hLight = plot(axL, NaN, NaN, "LineWidth",1.6); hLamp = stairs(axL, NaN, NaN);
ylim(axL,[0 105]); legend(axL,["LDR light level","Lamp PWM"],"Location","northwest");

axG = uiaxes(g); axG.Layout.Row = 2; axG.Layout.Column = 1;
title(axG,"Gas (MQ-135 raw ADC)"); grid(axG,"on"); hold(axG,"on");
hGas = plot(axG, NaN, NaN, "LineWidth",1.6);
hWarn = yline(axG, 1500, ":", "Warning"); hAlarm = yline(axG, 2500, ":", "Alarm");
ylim(axG,[0 4095]);

axW = uiaxes(g); axW.Layout.Row = 2; axW.Layout.Column = 2;
title(axW,"Windows and blinds"); grid(axW,"on"); hold(axW,"on");
hBl = stairs(axW, NaN, NaN, "LineWidth",1.4); hWo = stairs(axW, NaN, NaN, "LineWidth",1.4);
ylim(axW,[-5 105]); legend(axW,["Blinds closed %","Window open (100 = open)"],"Location","northwest");

status = uitextarea(g, "Editable","off", "FontName","Consolas");
status.Layout.Row = 3; status.Layout.Column = [1 2];

panel = uipanel(g, "Title","Commands"); panel.Layout.Row = [1 3]; panel.Layout.Column = 3;
pg = uigridlayout(panel, [17 2]); pg.RowHeight = repmat({30},1,17);
uilabel(pg,"Text","Setpoint (°C)"); spEdit = uieditfield(pg,"numeric","Value",25,"Limits",[15 35]);
b = uibutton(pg,"Text","Send setpoint","ButtonPushedFcn",@(~,~) send("smart-home/climate/cmd", struct("cmd","setpoint","value",spEdit.Value)));
b.Layout.Column = [1 2];
uilabel(pg,"Text","PIN"); pinEdit = uieditfield(pg,"text");
uibutton(pg,"Text","Unlock door","ButtonPushedFcn",@(~,~) pinAction("unlock"));
uibutton(pg,"Text","Disarm","ButtonPushedFcn",@(~,~) pinAction("disarm"));
uibutton(pg,"Text","Lock door","ButtonPushedFcn",@(~,~) send("smart-home/security/cmd", struct("cmd","lock")));
uibutton(pg,"Text","Arm","ButtonPushedFcn",@(~,~) send("smart-home/security/cmd", struct("cmd","arm")));
enrollBtn = uibutton(pg,"state","Text","Enroll next card","ValueChangedFcn",@(src,~) setEnroll(src.Value));
uibutton(pg,"Text","Forget all cards","ButtonPushedFcn",@(~,~) forgetCards());
uilabel(pg,"Text","New PIN"); newPinEdit = uieditfield(pg,"text");
b = uibutton(pg,"Text","Change PIN (needs current PIN above)","ButtonPushedFcn",@(~,~) changePin());
b.Layout.Column = [1 2];
uilabel(pg,"Text","Lighting");
lm = uidropdown(pg,"Items",["auto","on","off","dim"]);
uilabel(pg,"Text","Dim level %"); dimEdit = uieditfield(pg,"numeric","Value",50,"Limits",[0 100]);
b = uibutton(pg,"Text","Apply lighting","ButtonPushedFcn",@(~,~) send("smart-home/lighting/cmd", struct("cmd","mode","mode",lm.Value,"level",dimEdit.Value)));
b.Layout.Column = [1 2];
uibutton(pg,"Text","Open window","ButtonPushedFcn",@(~,~) send("smart-home/windows/cmd", struct("cmd","open")));
uibutton(pg,"Text","Close window","ButtonPushedFcn",@(~,~) send("smart-home/windows/cmd", struct("cmd","close")));
uilabel(pg,"Text","Blinds %"); blEdit = uieditfield(pg,"numeric","Value",0,"Limits",[0 100]);
uibutton(pg,"Text","Set blinds","ButtonPushedFcn",@(~,~) send("smart-home/windows/cmd", struct("cmd","blinds","pct",blEdit.Value)));
uibutton(pg,"Text","Windows auto","ButtonPushedFcn",@(~,~) send("smart-home/windows/cmd", struct("cmd","mode","window","auto","blinds","auto")));
b = uibutton(pg,"Text","Reset fire alarm","ButtonPushedFcn",@(~,~) send("smart-home/fire/cmd", struct("cmd","reset")));
b.Layout.Column = [1 2];
b = uibutton(pg,"Text","Save CSV now","ButtonPushedFcn",@(~,~) saveCsv());
b.Layout.Column = [1 2];

subscribe(mq, "smart-home/+/telemetry", Callback=@onTelemetry);
subscribe(mq, "smart-home/security/log", Callback=@onLog);
subscribe(mq, "smart-home/node/+/status", Callback=@onNode);
subscribe(mq, "smart-home/security/rfid/bits", Callback=@onRfidBit);

refresher = timer("ExecutionMode","fixedSpacing","Period",1,"TimerFcn",@(~,~) redraw());
start(refresher);

    function onTelemetry(topic, msg)
        try, d = jsondecode(char(msg)); catch, return, end
        t = seconds(datetime("now") - t0);
        switch extractBetween(string(topic), "smart-home/", "/telemetry")
            case "climate"
                if isfield(d,"temp_c")
                    clim(end+1,:) = {t, d.temp_c, d.humidity, d.setpoint, d.fan_pct, d.heater_pct};
                end
            case "lighting"
                light(end+1,:) = {t, d.light_pct, d.lamp_pct, double(d.occupied)};
            case "fire"
                fire(end+1,:) = {t, d.gas_raw, d.stage, double(d.flame)};
                hWarn.Value = d.warn_th; hAlarm.Value = d.alarm_th;
            case "windows"
                wins(end+1,:) = {t, d.blinds_pct, 100*double(d.window == "open")};
            case "security"
                state.security = d;
        end
    end

    function onRfidBit(~, msg)
        b = strtrim(char(msg));
        switch b
            case 'S'
                rfidBuf = ''; collecting = true;
            case {'0', '1'}
                if collecting && numel(rfidBuf) < 64
                    rfidBuf(end+1) = b;
                end
            case 'E'
                if ~collecting, return, end
                collecting = false;
                state.rfidFrame = string(rfidBuf);
                [uid, ok, reason] = rfid_decode(rfidBuf);
                if ~ok
                    state.rfidResult = "frame error: " + reason;
                    fprintf(fid, "%s,rfid_frame_error,matlab,%s\n", string(datetime("now")), reason);
                    return
                end
                if enrollNext
                    if ~any(strcmpi(uid, cfg.cards))
                        cfg.cards(end+1) = uid;
                        saveConfig(cfgFile, cfg);
                    end
                    setEnroll(false);
                    fprintf(fid, "%s,card_enrolled,matlab,%s\n", string(datetime("now")), uid);
                    logRemote("card_enrolled", uid);
                end
                granted = any(strcmpi(uid, cfg.cards));
                write(mq, "smart-home/security/rfid/result", ...
                    jsonencode(struct("uid", uid, "granted", granted, "source", "matlab")));
                if granted
                    state.rfidResult = "card " + uid + " matches, access granted";
                    verdict = "granted";
                else
                    state.rfidResult = "card " + uid + " does not match, access rejected";
                    verdict = "rejected";
                end
                fprintf(fid, "%s,rfid_%s,matlab,%s\n", string(datetime("now")), verdict, uid);
                logRemote("card_" + verdict, uid);
        end
    end

    function pinAction(what)
        entered = strtrim(string(pinEdit.Value));
        pinEdit.Value = "";
        if entered == ""
            state.pinResult = "type the PIN first"; return
        end
        ok = entered == cfg.pin;
        if ok && what == "unlock"
            send("smart-home/security/cmd", struct("cmd","unlock"));
            state.pinResult = "PIN correct, door unlocked";
        elseif ok
            send("smart-home/security/cmd", struct("cmd","disarm"));
            state.pinResult = "PIN correct, alarm disarmed";
        else
            send("smart-home/security/cmd", struct("cmd","pin_rejected"));
            state.pinResult = "wrong PIN";
        end
        fprintf(fid, "%s,pin_%s,matlab,%s\n", string(datetime("now")), ...
            string(what), ternary(ok, "correct", "wrong"));
    end

    function setEnroll(on)
        enrollNext = on;
        enrollBtn.Value = on;
        if on
            enrollBtn.Text = "Waiting for card...";
            state.rfidResult = "enroll mode: scan the card to save it as a correct code";
        else
            enrollBtn.Text = "Enroll next card";
        end
    end

    function forgetCards()
        if uiconfirm(fig, "Remove all saved card codes?", "Forget cards", ...
                "Options", ["Remove", "Cancel"], "DefaultOption", 2) == "Remove"
            cfg.cards = strings(1, 0);
            saveConfig(cfgFile, cfg);
            state.rfidResult = "all card codes removed";
        end
    end

    function changePin()
        cur = strtrim(string(pinEdit.Value)); nw = strtrim(string(newPinEdit.Value));
        pinEdit.Value = ""; newPinEdit.Value = "";
        if cur ~= cfg.pin
            state.pinResult = "current PIN is wrong, PIN not changed"; return
        end
        if strlength(nw) < 4 || ~all(isstrprop(nw, "digit"))
            state.pinResult = "new PIN must be at least 4 digits"; return
        end
        cfg.pin = nw;
        saveConfig(cfgFile, cfg);
        state.pinResult = "PIN changed";
    end

    function logRemote(ev, detail)
        try
            write(mq, "smart-home/security/log", jsonencode(struct("event", ev, ...
                "source", "matlab", "detail", detail)));
        catch
        end
    end

    function onLog(~, msg)
        try, d = jsondecode(char(msg)); catch, return, end
        det = ""; if isfield(d,"detail"), det = string(d.detail); end
        fprintf(fid, "%s,%s,%s,%s\n", string(datetime("now")), d.event, d.source, det);
    end

    function onNode(topic, msg)
        parts = split(string(topic), "/");
        state.nodes.(parts(3)) = string(msg);
    end

    function send(topic, s)
        s.source = "matlab";
        write(mq, topic, jsonencode(s));
    end

    function redraw()
        if ~isvalid(fig), return, end
        tn = seconds(datetime("now") - t0);
        lim = [max(0, tn - winSec), max(tn, 10)];
        setxy(hT, clim.t, clim.temp); setxy(hSP, clim.t, clim.setpoint); setxy(hFan, clim.t, clim.fan);
        setxy(hLight, light.t, light.light); setxy(hLamp, light.t, light.lamp);
        setxy(hGas, fire.t, fire.gas);
        setxy(hBl, wins.t, wins.blinds); setxy(hWo, wins.t, wins.window_open);
        for ax = [axT axL axG axW], xlim(ax, lim); end
        status.Value = statusText();
        drawnow limitrate
    end

    function setxy(h, x, y), set(h, "XData", x, "YData", y); end

    function txt = statusText()
        s = state.security;
        txt = string(sprintf("ESP32 (security + Wi-Fi): %s   Uno (climate, lighting, fire, windows): %s", state.nodes.esp32, state.nodes.uno));
        if isfield(s, "armed")
            txt = [txt; string(sprintf("Security: armed=%d locked=%d door=%s window=%s intrusion=%d failed=%d lockout=%ds", ...
                s.armed, s.locked, s.door, s.window, s.intrusion, s.fail_count, s.lockout_s))];
        end
        if ~isempty(fire)
            stages = ["normal","WARNING","FIRE ALARM"];
            ex = ""; if fire.stage(end) >= 1, ex = "  exhaust ON (climate fan 100%)"; end
            txt = [txt; string(sprintf("Fire/gas: %s  gas=%d  flame=%d", stages(fire.stage(end)+1), fire.gas(end), fire.flame(end))) + ex];
        end
        if ~isempty(clim)
            txt = [txt; string(sprintf("Climate: %.1f °C (setpoint %.1f)  %.0f %%RH  fan %d%%  heater %d%%", ...
                clim.temp(end), clim.setpoint(end), clim.hum(end), clim.fan(end), clim.heater(end)))];
        end
        txt = [txt; "RFID frame: " + state.rfidFrame; "RFID decision: " + state.rfidResult];
        if isempty(cfg.cards)
            txt = [txt; "Correct card codes: none yet, press Enroll next card and scan your card"];
        else
            txt = [txt; "Correct card codes: " + strjoin(cfg.cards, ", ")];
        end
        if state.pinResult ~= "", txt = [txt; "PIN: " + state.pinResult]; end
        txt = [txt; "Security log file: " + logFile];
    end

    function saveCsv()
        stamp = string(datetime("now","Format","yyyyMMdd_HHmmss"));
        writetable(clim,  fullfile(here, "climate_"  + stamp + ".csv"));
        writetable(light, fullfile(here, "lighting_" + stamp + ".csv"));
        writetable(fire,  fullfile(here, "fire_"     + stamp + ".csv"));
        writetable(wins,  fullfile(here, "windows_"  + stamp + ".csv"));
        fprintf("Saved CSV files with stamp %s\n", stamp);
    end

    function onClose(~, ~)
        try, write(mq, "smart-home/node/matlab/status", "offline", Retain=true); catch, end
        try, stop(refresher); delete(refresher); catch, end
        saveCsv();
        try, fclose(fid); catch, end
        mq = [];
        delete(fig);
    end
end

function cfg = loadConfig(file)
cfg = struct("pin", "1234", "cards", strings(1, 0));
if isfile(file)
    try
        d = jsondecode(fileread(file));
        if isfield(d, "pin"), cfg.pin = string(d.pin); end
        if isfield(d, "cards") && ~isempty(d.cards), cfg.cards = string(d.cards(:))'; end
    catch
        warning("Could not read %s, using defaults", file);
    end
end
end

function saveConfig(file, cfg)
d = struct("pin", cfg.pin, "cards", {cellstr(cfg.cards)});
fh = fopen(file, "w");
fprintf(fh, "%s", jsonencode(d, PrettyPrint=true));
fclose(fh);
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end
