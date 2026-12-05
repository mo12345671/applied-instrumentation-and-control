function door_keypad(mdl)

if nargin < 1, mdl = 'smart_house_sim'; end
here = fileparts(mfilename('fullpath'));
cfgFile = fullfile(here, 'access_config.json');
entered = '';

fig = uifigure('Name', 'Door keypad', 'Position', [100 100 380 640], 'Resize', 'off');
fig.WindowKeyPressFcn = @onKey;
fig.CloseRequestFcn = @onClose;
g = uigridlayout(fig, [12 3]);
g.RowHeight = {44, 30, 46, 46, 46, 46, 8, 34, 34, 34, 8, '1x'};
g.ColumnWidth = {'1x', '1x', '1x'};

screen = uilabel(g, 'Text', 'Enter PIN', 'FontSize', 24, 'HorizontalAlignment', 'center', ...
    'BackgroundColor', [0.13 0.16 0.18], 'FontColor', [0.9 0.95 0.93]);
screen.Layout.Row = 1; screen.Layout.Column = [1 3];
msg = uilabel(g, 'Text', 'Simulation running. Default PIN is 1234.', 'HorizontalAlignment', 'center', 'WordWrap', 'on');
msg.Layout.Row = 2; msg.Layout.Column = [1 3];

keys = {'1','2','3';'4','5','6';'7','8','9';'Clear','0','Delete'};
for r = 1:4
    for c = 1:3
        k = keys{r, c};
        b = uibutton(g, 'Text', k, 'FontSize', 18, 'ButtonPushedFcn', @(~,~) press(k));
        b.Layout.Row = r + 2; b.Layout.Column = c;
    end
end

b = uibutton(g, 'Text', 'Unlock door', 'FontWeight', 'bold', 'BackgroundColor', [0.24 0.8 0.53], ...
    'ButtonPushedFcn', @(~,~) submit('unlock'));
b.Layout.Row = 8; b.Layout.Column = [1 2];
b = uibutton(g, 'Text', 'Disarm', 'ButtonPushedFcn', @(~,~) submit('disarm'));
b.Layout.Row = 8; b.Layout.Column = 3;
b = uibutton(g, 'Text', 'Arm alarm', 'ButtonPushedFcn', @(~,~) act('arm', 1, 'Arm sent'));
b.Layout.Row = 9; b.Layout.Column = 1;
b = uibutton(g, 'Text', 'Lock door', 'ButtonPushedFcn', @(~,~) act('arm', 4, 'Lock sent'));
b.Layout.Row = 9; b.Layout.Column = 2;
doorBtn = uibutton(g, 'state', 'Text', 'Open door', 'ValueChangedFcn', @(src,~) level('door', src));
doorBtn.Layout.Row = 9; doorBtn.Layout.Column = 3;
b = uibutton(g, 'Text', 'Scan correct card', 'ButtonPushedFcn', @(~,~) act('rfid', 1, 'Card scanned, frame going to MATLAB'));
b.Layout.Row = 10; b.Layout.Column = 1;
b = uibutton(g, 'Text', 'Scan unknown card', 'ButtonPushedFcn', @(~,~) act('rfid', 2, 'Unknown card scanned'));
b.Layout.Row = 10; b.Layout.Column = 2;
hallBtn = uibutton(g, 'state', 'Text', 'Walk past hall IR', 'ValueChangedFcn', @(src,~) level('hall', src));
hallBtn.Layout.Row = 10; hallBtn.Layout.Column = 3;

status = uitextarea(g, 'Editable', 'off', 'FontName', 'Consolas', 'FontSize', 13);
status.Layout.Row = 12; status.Layout.Column = [1 3];

tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.5, 'TimerFcn', @(~,~) refresh());
start(tmr);

    function press(k)
        switch k
            case 'Clear', entered = '';
            case 'Delete', if ~isempty(entered), entered(end) = []; end
            otherwise, if numel(entered) < 8, entered(end+1) = k; end
        end
        if isempty(entered)
            screen.Text = 'Enter PIN';
        else
            screen.Text = repmat(char(8226), 1, numel(entered));
        end
    end

    function onKey(~, e)
        if any(strcmp(e.Key, {'0','1','2','3','4','5','6','7','8','9'}))
            press(e.Key);
        elseif startsWith(e.Key, 'numpad') && numel(e.Key) == 7
            press(e.Key(end));
        elseif strcmp(e.Key, 'backspace')
            press('Delete');
        elseif strcmp(e.Key, 'escape')
            press('Clear');
        elseif strcmp(e.Key, 'return')
            submit('unlock');
        end
    end

    function submit(what)
        if isempty(entered)
            msg.Text = 'Type the PIN first.';
            return
        end
        ok = strcmp(entered, currentPin());
        entered = ''; press('Clear');
        if strcmp(what, 'unlock')
            act('pin', 1 + ~ok, ternary(ok, 'PIN correct, unlocking the door', 'Wrong PIN'));
        else
            act('arm', 2 + ~ok, ternary(ok, 'PIN correct, disarming', 'Wrong PIN'));
        end
    end

    function act(name, value, text)
        sh_keypad('set', name, value);
        msg.Text = text;
    end

    function level(name, src)
        sh_keypad('set', name, double(src.Value));
        if strcmp(name, 'door')
            src.Text = ternary(src.Value, 'Close door', 'Open door');
        else
            src.Text = ternary(src.Value, 'Leave the hall', 'Walk past hall IR');
        end
    end

    function refresh()
        if ~isvalid(fig), return, end
        running = bdIsLoaded(mdl) && ~strcmp(get_param(mdl, 'SimulationStatus'), 'stopped');
        v = sh_keypad('read');
        if numel(v) < 15
            status.Value = ternary(running, "Waiting for the model...", "The simulation is not running. Close this window and run run_smart_house_interactive.");
            return
        end
        lockout = v(14);
        lines = [
            "Door lock     : " + ternary(v(11) > 0.5, "Locked", "UNLOCKED")
            "Alarm         : " + ternary(v(13) > 0.5, "INTRUSION", ternary(v(12) > 0.5, "Armed", "Disarmed"))
            "Failed tries  : " + string(v(15)) + " of 3"
            "Lockout       : " + ternary(lockout > 0, string(ceil(lockout)) + " s left", "none")
            "Door          : " + ternary(v(23) > 0.5, "open", "closed")
            "Temperature   : " + sprintf("%.1f °C", v(1))
            ""
            "Correct PIN is checked by MATLAB against"
            "access_config.json. Change it in"
            "smart_house_monitor (Change PIN)."];
        if ~running, lines(end+1) = "Simulation stopped."; end
        status.Value = lines;
    end

    function p = currentPin()
        p = '1234';
        if isfile(cfgFile)
            try
                d = jsondecode(fileread(cfgFile));
                if isfield(d, 'pin'), p = char(string(d.pin)); end
            catch
            end
        end
    end

    function onClose(~, ~)
        try, stop(tmr); delete(tmr); catch, end
        try
            if bdIsLoaded(mdl) && ~strcmp(get_param(mdl, 'SimulationStatus'), 'stopped')
                set_param(mdl, 'SimulationCommand', 'stop');
            end
            set_param(mdl, 'StopTime', '300', 'EnablePacing', 'off');
        catch
        end
        assignin('base', 'SH_LIVE', 0);
        sh_keypad('reset');
        delete(fig);
    end
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end
