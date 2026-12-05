function out = sh_keypad(action, varargin)

global SH_KEY SH_KEY_STATE
out = [];
if isempty(SH_KEY) || strcmp(action, 'reset')
    SH_KEY = struct('pin', 0, 'arm', 0, 'rfid', 0, 'door', 0, 'hall', 0, 'reset', 0);
    if strcmp(action, 'reset'), SH_KEY_STATE = []; return, end
end
switch action
    case 'get'
        out = [SH_KEY.pin SH_KEY.arm SH_KEY.rfid SH_KEY.door SH_KEY.hall SH_KEY.reset];
        SH_KEY.pin = 0; SH_KEY.arm = 0; SH_KEY.rfid = 0; SH_KEY.reset = 0;
    case 'state'
        SH_KEY_STATE = double(varargin{1}(:))';
    case 'set'
        SH_KEY.(varargin{1}) = varargin{2};
    case 'read'
        out = SH_KEY_STATE;
end
end
