function build_smart_house_model()

here = fileparts(mfilename('fullpath'));
cd(here);
mdl = 'smart_house_sim';
if bdIsLoaded(mdl), close_system(mdl, 0); end
slx = fullfile(here, [mdl '.slx']);
if isfile(slx), delete(slx); end

new_system(mdl);
set_param(mdl, 'SolverType', 'Fixed-step', 'Solver', 'FixedStepDiscrete', ...
    'FixedStep', '0.1', 'StopTime', '300', ...
    'InitFcn', 'if ~exist(''SH_LIVE'',''var''), SH_LIVE = 0; end', ...
    'StopFcn', 'try, sh_mqtt(''close''); catch, end');

blk(mdl, 'Clock', 'simulink/Sources/Clock');
blk(mdl, 'Live mode', 'simulink/Sources/Constant', 'Value', 'SH_LIVE');
fn(mdl, here, 'Scenario', 'scenario.m');

fn(mdl, here, 'Climate controller', 'climate_ctrl.m');
blk(mdl, 'Thermal mux', 'simulink/Signal Routing/Mux', 'Inputs', '4');
blk(mdl, 'Room thermal model', 'simulink/User-Defined Functions/Fcn', ...
    'Expr', '(u(1)-u(4))/60 - 5.8e-4*u(2) + 1e-3*u(3)');
blk(mdl, 'Room temperature', 'simulink/Discrete/Discrete-Time Integrator', ...
    'InitialCondition', '24');
blk(mdl, 'DHT22 noise', 'simulink/Sources/Random Number', ...
    'Variance', '0.0025', 'Seed', '1', 'SampleTime', '0.1');
blk(mdl, 'DHT22 sum', 'simulink/Math Operations/Sum', 'Inputs', '++');
blk(mdl, 'DHT22 resolution', 'simulink/Discontinuities/Quantizer', ...
    'QuantizationInterval', '0.1');
logBlocks(mdl, 'Climate', 'climate', 6);

fn(mdl, here, 'Lighting controller', 'lighting_ctrl.m');
blk(mdl, 'Light mux', 'simulink/Signal Routing/Mux', 'Inputs', '3');
blk(mdl, 'Room light model', 'simulink/User-Defined Functions/Fcn', ...
    'Expr', 'u(1)*(1-0.003*u(2)) + 0.6*u(3)');
blk(mdl, 'Light limits', 'simulink/Discontinuities/Saturation', ...
    'UpperLimit', '100', 'LowerLimit', '0');
blk(mdl, 'LDR response', 'simulink/Discrete/Discrete Transfer Fcn', ...
    'Numerator', '[0 0.3]', 'Denominator', '[1 -0.7]', 'SampleTime', '0.1');
logBlocks(mdl, 'Lighting', 'lighting', 5);

fn(mdl, here, 'Security controller', 'security_ctrl.m');
fn(mdl, here, 'RFID reader (ESP32)', 'rfid_reader.m');
fn(mdl, here, 'RFID decoder (MATLAB)', 'rfid_decoder.m');
blk(mdl, 'Lock servo angle', 'simulink/User-Defined Functions/Fcn', 'Expr', '90*(1-u(1))');
blk(mdl, 'Lock servo', 'simulink/Discontinuities/Rate Limiter', ...
    'RisingSlewLimit', '180', 'FallingSlewLimit', '-180');
logBlocks(mdl, 'Security', 'security', 12);

fn(mdl, here, 'Fire controller', 'fire_ctrl.m');
blk(mdl, 'Gas mux', 'simulink/Signal Routing/Mux', 'Inputs', '5');
blk(mdl, 'Kitchen gas model', 'simulink/User-Defined Functions/Fcn', ...
    'Expr', 'u(1)*(1-u(2)) - (u(3)-700)*(0.01+0.0002*u(4)+0.0003*u(5))');
blk(mdl, 'Gas concentration', 'simulink/Discrete/Discrete-Time Integrator', ...
    'InitialCondition', '700');
blk(mdl, 'MQ-135 response', 'simulink/Discrete/Discrete Transfer Fcn', ...
    'Numerator', '[0 0.05]', 'Denominator', '[1 -0.95]', 'SampleTime', '0.1', ...
    'InitialStates', '14000');
logBlocks(mdl, 'Fire', 'fire', 6);

fn(mdl, here, 'Windows controller', 'windows_ctrl.m');
blk(mdl, 'Window motor speed', 'simulink/Math Operations/Gain', 'Gain', '20');
blk(mdl, 'Window position', 'simulink/Discrete/Discrete-Time Integrator', ...
    'InitialCondition', '0', 'LimitOutput', 'on', ...
    'UpperSaturationLimit', '100', 'LowerSaturationLimit', '0');
blk(mdl, 'Closed limit switch', 'simulink/Logic and Bit Operations/Compare To Constant', ...
    'relop', '<=', 'const', '0.5');
blk(mdl, 'Fully open (plant)', 'simulink/Logic and Bit Operations/Compare To Constant', ...
    'relop', '>=', 'const', '99.5');
blk(mdl, 'Fully open value', 'simulink/Signal Attributes/Data Type Conversion', 'OutDataTypeStr', 'double');
blk(mdl, 'Blinds servo', 'simulink/Discontinuities/Rate Limiter', ...
    'RisingSlewLimit', '50', 'FallingSlewLimit', '-50');
logBlocks(mdl, 'Windows', 'windows', 7);

blk(mdl, 'Telemetry mux', 'simulink/Signal Routing/Mux', 'Inputs', '29');

fn(mdl, here, 'Shared buzzer', 'buzzer.m');
logBlocks(mdl, 'Buzzer', 'buzzer', 1);
fn(mdl, here, 'MQTT bridge', 'mqtt_bridge.m');
blk(mdl, 'Terminator', 'simulink/Sinks/Terminator');

S = 'Scenario';
W = {
 'Clock/1', 'Scenario/1', 't'
 'Live mode/1', 'Scenario/2', 'live'
 'Clock/1', 'MQTT bridge/1', ''
 'Live mode/1', 'MQTT bridge/2', ''
 'Telemetry mux/1', 'MQTT bridge/3', 'telemetry'
 'MQTT bridge/1', 'Terminator/1', ''
 [S '/1'], 'Thermal mux/1', 'T_outside'
 'Climate controller/1', 'Thermal mux/2', 'fan_pct'
 'Climate controller/2', 'Thermal mux/3', 'heater_pct'
 'Room temperature/1', 'Thermal mux/4', 'T_room'
 'Thermal mux/1', 'Room thermal model/1', ''
 'Room thermal model/1', 'Room temperature/1', 'dT_dt'
 'Room temperature/1', 'DHT22 sum/1', ''
 'DHT22 noise/1', 'DHT22 sum/2', ''
 'DHT22 sum/1', 'DHT22 resolution/1', ''
 'DHT22 resolution/1', 'Climate controller/1', 'T_meas'
 [S '/14'], 'Climate controller/2', 'setpoint'
 'Fire controller/1', 'Climate controller/3', ''
 'DHT22 resolution/1', 'Climate log/1', ''
 [S '/14'], 'Climate log/2', ''
 [S '/1'], 'Climate log/3', ''
 'Climate controller/1', 'Climate log/4', ''
 'Climate controller/2', 'Climate log/5', ''
 'Climate controller/3', 'Climate log/6', 'over_temp'
 [S '/3'], 'Light mux/1', 'daylight'
 'Blinds servo/1', 'Light mux/2', 'blinds_pct'
 'Lighting controller/1', 'Light mux/3', 'lamp_pct'
 'Light mux/1', 'Room light model/1', ''
 'Room light model/1', 'Light limits/1', ''
 'Light limits/1', 'LDR response/1', 'light_true'
 'LDR response/1', 'Lighting controller/1', 'light_meas'
 [S '/4'], 'Lighting controller/2', 'ir_room'
 [S '/16'], 'Lighting controller/3', 'light_mode'
 [S '/17'], 'Lighting controller/4', 'dim_level'
 [S '/3'], 'Lighting log/1', ''
 'LDR response/1', 'Lighting log/2', ''
 'Lighting controller/1', 'Lighting log/3', ''
 'Lighting controller/2', 'Lighting log/4', 'occupied'
 [S '/16'], 'Lighting log/5', ''
 [S '/9'], 'RFID reader (ESP32)/1', 'card'
 'RFID reader (ESP32)/1', 'RFID decoder (MATLAB)/1', 'D0'
 'RFID reader (ESP32)/2', 'RFID decoder (MATLAB)/2', 'D1'
 'RFID decoder (MATLAB)/1', 'Security controller/1', 'rfid_result'
 'RFID reader (ESP32)/1', 'Security log/8', ''
 'RFID reader (ESP32)/2', 'Security log/9', ''
 'RFID decoder (MATLAB)/1', 'Security log/10', ''
 'RFID decoder (MATLAB)/3', 'Security log/11', 'frame_error'
 'RFID decoder (MATLAB)/2', 'Security log/12', 'card_code'
 [S '/10'], 'Security controller/2', 'pin'
 [S '/11'], 'Security controller/3', 'door'
 [S '/12'], 'Security controller/4', 'window_contact'
 'Window position/1', 'Security controller/5', 'window_pos'
 [S '/5'], 'Security controller/6', 'ir_hall'
 [S '/13'], 'Security controller/7', 'arm_cmd'
 'Fire controller/1', 'Security controller/8', 'fire_stage'
 'Security controller/1', 'Lock servo angle/1', 'locked'
 'Lock servo angle/1', 'Lock servo/1', ''
 'Security controller/1', 'Security log/1', ''
 'Security controller/2', 'Security log/2', 'armed'
 'Security controller/3', 'Security log/3', 'intrusion'
 'Security controller/4', 'Security log/4', 'lockout_s'
 'Security controller/5', 'Security log/5', 'sec_alarm'
 'Security controller/6', 'Security log/6', 'fail_count'
 'Lock servo/1', 'Security log/7', 'lock_angle'
 [S '/6'], 'Gas mux/1', 'gas_leak'
 'Fire controller/2', 'Gas mux/2', 'valve_closed'
 'Gas concentration/1', 'Gas mux/3', 'gas_true'
 'Window position/1', 'Gas mux/4', ''
 'Climate controller/1', 'Gas mux/5', ''
 'Gas mux/1', 'Kitchen gas model/1', ''
 'Kitchen gas model/1', 'Gas concentration/1', 'dG_dt'
 'Gas concentration/1', 'MQ-135 response/1', ''
 'MQ-135 response/1', 'Fire controller/1', 'gas_meas'
 [S '/7'], 'Fire controller/2', 'flame'
 [S '/15'], 'Fire controller/3', 'fire_reset'
 'MQ-135 response/1', 'Fire log/1', ''
 'Fire controller/1', 'Fire log/2', ''
 'Fire controller/2', 'Fire log/3', ''
 [S '/7'], 'Fire log/4', ''
 'Fire controller/3', 'Fire log/5', 'fire_alarm'
 'Climate controller/4', 'Fire log/6', 'exhaust'
 'Closed limit switch/1', 'Windows controller/1', 'at_closed'
 'DHT22 resolution/1', 'Windows controller/2', ''
 'LDR response/1', 'Windows controller/3', ''
 [S '/8'], 'Windows controller/4', 'rain_raw'
 'Fire controller/1', 'Windows controller/5', ''
 'Security controller/2', 'Windows controller/6', ''
 'Windows controller/1', 'Window motor speed/1', 'motor'
 'Window motor speed/1', 'Window position/1', ''
 'Window position/1', 'Closed limit switch/1', ''
 'Window position/1', 'Fully open (plant)/1', ''
 'Fully open (plant)/1', 'Fully open value/1', ''
 'Fully open value/1', 'Windows log/7', ''
 'Windows controller/2', 'Blinds servo/1', 'blinds_cmd'
 'Window position/1', 'Windows log/1', ''
 'Blinds servo/1', 'Windows log/2', ''
 'Windows controller/3', 'Windows log/3', 'raining'
 'Windows controller/4', 'Windows log/4', 'vent_open'
 'Windows controller/1', 'Windows log/5', ''
 'Windows controller/5', 'Windows log/6', 'window_state'
 'Clock/1', 'Shared buzzer/1', ''
 'Fire controller/1', 'Shared buzzer/2', ''
 'Security controller/5', 'Shared buzzer/3', ''
 'Security controller/3', 'Shared buzzer/4', ''
 'Climate controller/3', 'Shared buzzer/5', ''
 'Shared buzzer/1', 'Buzzer log/1', 'buzzer'
 };
for k = 1:size(W, 1)
    ln(mdl, W{k, 1}, W{k, 2}, W{k, 3});
end
for g = ["Climate" "Lighting" "Security" "Fire" "Windows" "Buzzer"]
    ln(mdl, g + " log/1", g + " data/1", '');
    ln(mdl, g + " log/1", g + " scope/1", '');
end

tx = {'DHT22 resolution/1', [S '/2'], [S '/14'], 'Climate controller/1', ...
      'Climate controller/2', 'Climate controller/3', 'LDR response/1', ...
      'Lighting controller/1', 'Lighting controller/2', [S '/16'], ...
      'Security controller/1', 'Security controller/2', 'Security controller/3', ...
      'Security controller/4', 'Security controller/6', 'MQ-135 response/1', ...
      'Fire controller/1', [S '/7'], 'Window position/1', 'Blinds servo/1', ...
      'Windows controller/3', 'Windows controller/4', [S '/11'], [S '/5'], ...
      [S '/8'], 'Windows controller/1', 'Windows controller/5', 'Shared buzzer/1', ...
      'Climate controller/4'};
for k = 1:numel(tx)
    ln(mdl, tx{k}, sprintf('Telemetry mux/%d', k), '');
end

grp(mdl, 'Test scenario', {'Clock', 'Live mode', 'Scenario'});
grp(mdl, 'A1 Climate control', {'Climate controller', 'Thermal mux', 'Room thermal model', ...
    'Room temperature', 'DHT22 noise', 'DHT22 sum', 'DHT22 resolution', ...
    'Climate log', 'Climate data', 'Climate scope'});
grp(mdl, 'A2 Smart lighting', {'Lighting controller', 'Light mux', 'Room light model', ...
    'Light limits', 'LDR response', 'Lighting log', 'Lighting data', 'Lighting scope'});
grp(mdl, 'A3 Security and access', {'RFID reader (ESP32)', 'RFID decoder (MATLAB)', 'Security controller', 'Lock servo angle', 'Lock servo', ...
    'Security log', 'Security data', 'Security scope'});
grp(mdl, 'B3 Fire and gas safety', {'Fire controller', 'Gas mux', 'Kitchen gas model', ...
    'Gas concentration', 'MQ-135 response', 'Fire log', 'Fire data', 'Fire scope'});
grp(mdl, 'B4 Windows and blinds', {'Windows controller', 'Window motor speed', ...
    'Window position', 'Closed limit switch', 'Fully open (plant)', 'Fully open value', 'Blinds servo', ...
    'Windows log', 'Windows data', 'Windows scope'});
grp(mdl, 'Buzzer (shared)', {'Shared buzzer', 'Buzzer log', 'Buzzer data', 'Buzzer scope'});
grp(mdl, 'MQTT bridge (live mode)', {'Telemetry mux', 'MQTT bridge', 'Terminator'});

while fixSelfLoop(mdl), end
subs = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem');
for k = 1:numel(subs)
    try, Simulink.BlockDiagram.arrangeSystem(subs{k}); catch, end
end

lay = {
    'Test scenario',            150, 60,  [0.92 0.92 0.92]
    'Buzzer (shared)',          150, 0,   [0.92 0.92 0.92]
    'A1 Climate control',       720, 60,  [0.85 0.92 1.00]
    'A2 Smart lighting',        720, 0,   [0.85 0.92 1.00]
    'A3 Security and access',   720, 0,   [0.85 0.92 1.00]
    'B3 Fire and gas safety',  1290, 60,  [1.00 0.92 0.80]
    'B4 Windows and blinds',   1290, 0,   [1.00 0.92 0.80]
    'MQTT bridge (live mode)', 1860, 60,  [1.00 1.00 0.85]};
yNext = containers.Map('KeyType', 'double', 'ValueType', 'double');
for k = 1:size(lay, 1)
    b = [mdl '/' lay{k, 1}];
    ph = get_param(b, 'PortHandles');
    h = max(60, 26 * max(numel(ph.Inport), numel(ph.Outport)) + 20);
    x = lay{k, 2};
    if lay{k, 3} > 0, y = lay{k, 3}; else, y = yNext(x); end
    set_param(b, 'Position', [x y x + 200 y + h], 'BackgroundColor', mat2str(lay{k, 4}));
    yNext(x) = y + h + 90;
end
gotoFrom(mdl);

save_system(mdl, slx);
open_system(mdl);
fprintf('Built %s\n', slx);
end

function blk(mdl, name, lib, varargin)
add_block(lib, [mdl '/' name], varargin{:});
end

function fn(mdl, here, name, file)
path = [mdl '/' name];
add_block('simulink/User-Defined Functions/MATLAB Function', path);
ch = sfroot().find('-isa', 'Stateflow.EMChart', 'Path', path);
ch.Script = fileread(fullfile(here, 'blocks', file));
ph = get_param(path, 'PortHandles');
h = 30 * max(numel(ph.Inport), numel(ph.Outport)) + 20;
set_param(path, 'Position', [0 0 240 h]);
end

function logBlocks(mdl, prefix, var, n)
blk(mdl, [prefix ' log'], 'simulink/Signal Routing/Mux', 'Inputs', num2str(n));
blk(mdl, [prefix ' data'], 'simulink/Sinks/To Workspace', ...
    'VariableName', var, 'SaveFormat', 'Timeseries');
blk(mdl, [prefix ' scope'], 'simulink/Sinks/Scope');
end

function ln(mdl, src, dst, name)
h = add_line(mdl, char(src), char(dst), 'autorouting', 'smart');
if ~isempty(name)
    set_param(h, 'Name', name);
end
end

function fixed = fixSelfLoop(mdl)
fixed = false;
subs = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem');
for s = 1:numel(subs)
    sub = subs{s};
    ph = get_param(sub, 'PortHandles');
    for k = 1:numel(ph.Outport)
        lh = get_param(ph.Outport(k), 'Line');
        if lh == -1, continue, end
        dst = get_param(lh, 'DstPortHandle');
        dst = dst(dst > 0);
        own = dst(ismember(dst, ph.Inport));
        if isempty(own), continue, end
        d = own(1);
        n = get_param(d, 'PortNumber');
        ob = find_system(sub, 'SearchDepth', 1, 'BlockType', 'Outport', 'Port', num2str(k));
        obp = get_param(ob{1}, 'PortHandles');
        src = get_param(get_param(obp.Inport, 'Line'), 'SrcPortHandle');
        ib = find_system(sub, 'SearchDepth', 1, 'BlockType', 'Inport', 'Port', num2str(n));
        ibp = get_param(ib{1}, 'PortHandles');
        il = get_param(ibp.Outport, 'Line');
        idst = get_param(il, 'DstPortHandle');
        idst = idst(idst > 0);
        delete_line(mdl, ph.Outport(k), d);
        delete_line(il);
        delete_block(ib{1});
        for q = idst(:)'
            add_line(sub, src, q, 'autorouting', 'smart');
        end
        fixed = true;
        return
    end
end
end

function gotoFrom(mdl)
subs = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem');
used = {};
for s = 1:numel(subs)
    ph = get_param(subs{s}, 'PortHandles');
    for k = 1:numel(ph.Outport)
        op = ph.Outport(k);
        lh = get_param(op, 'Line');
        if lh == -1, continue, end
        dst = get_param(lh, 'DstPortHandle');
        dst = dst(dst > 0);
        delete_line(lh);
        for d = dst(:)'
            l2 = get_param(d, 'Line');
            if l2 ~= -1, delete_line(l2); end
        end
        ob = find_system(subs{s}, 'SearchDepth', 1, 'BlockType', 'Outport', 'Port', num2str(k));
        tag = matlab.lang.makeValidName(regexprep(get_param(ob{1}, 'Name'), '(?<=\D)\d+$', ''));
        try, set_param(ob{1}, 'Name', tag); catch, end
        tag = matlab.lang.makeUniqueStrings(tag, used);
        used{end + 1} = tag;
        p = get_param(op, 'Position');
        g = add_block('simulink/Signal Routing/Goto', [mdl '/Goto ' tag], 'MakeNameUnique', 'on', ...
            'GotoTag', tag, 'ShowName', 'off', 'Position', [p(1)+25 p(2)-8 p(1)+135 p(2)+8]);
        gp = get_param(g, 'PortHandles');
        add_line(mdl, op, gp.Inport);
        for d = dst(:)'
            q = get_param(d, 'Position');
            f = add_block('simulink/Signal Routing/From', [mdl '/From ' tag], 'MakeNameUnique', 'on', ...
                'GotoTag', tag, 'ShowName', 'off', 'Position', [q(1)-135 q(2)-8 q(1)-25 q(2)+8]);
            fp = get_param(f, 'PortHandles');
            add_line(mdl, fp.Outport, d);
            parent = get_param(d, 'Parent');
            ib = find_system(parent, 'SearchDepth', 1, 'BlockType', 'Inport', ...
                'Port', num2str(get_param(d, 'PortNumber')));
            if ~isempty(ib) && ~strcmp(get_param(ib{1}, 'Name'), tag)
                try
                    set_param(ib{1}, 'Name', tag);
                catch
                    try, set_param(ib{1}, 'Name', [tag '_' num2str(get_param(d, 'PortNumber'))]); catch, end
                end
            end
        end
    end
end
end

function grp(mdl, name, names)
h = zeros(1, numel(names));
for k = 1:numel(names)
    h(k) = get_param([mdl '/' names{k}], 'Handle');
end
before = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem');
Simulink.BlockDiagram.createSubsystem(h);
after = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem');
added = setdiff(after, before);
set_param(added{1}, 'Name', name);
end
