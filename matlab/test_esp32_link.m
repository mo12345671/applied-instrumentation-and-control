function test_esp32_link(port, doUpload)

if nargin < 1, port = "COM13"; end
if nargin < 2, doUpload = true; end

here   = fileparts(mfilename('fullpath'));
sketch = fullfile(here, '..', 'firmware', 'smart_house_esp32');
logf   = fullfile(here, 'test_esp32_link.log');
fid = fopen(logf, 'w'); cleanup = onCleanup(@() fclose(fid));
say = @(s) [fprintf('%s\n', s), fprintf(fid, '%s\n', s)];

delete(serialportfind);

if doUpload
    cli = findCli();
    if cli == ""
        say("arduino-cli.exe not found. Upload from the Arduino IDE, then run test_esp32_link(""COM13"", false)");
        return
    end
    cfg = fullfile(getenv('USERPROFILE'), '.arduinoIDE', 'arduino-cli.yaml');
    cfgArg = "";
    if isfile(cfg), cfgArg = sprintf('--config-file "%s" ', cfg); end
    cmd = sprintf('"%s" %scompile --fqbn esp32:esp32:esp32 --upload -p %s "%s" 2>&1', ...
        cli, cfgArg, port, sketch);
    say("Compiling and uploading, this takes 1 to 3 minutes...");
    say(cmd);
    [st, out] = system(cmd);
    say(out);
    if st ~= 0
        say("Upload failed (see above). If it stuck at Connecting, hold BOOT and run again.");
        return
    end
    say("Upload done.");
end

say(sprintf("Opening %s at 115200 and resetting the ESP32...", port));
s = serialport(port, 115200, "Timeout", 1);
configureTerminator(s, "LF");
setDTR(s, false); setRTS(s, true);  pause(0.15);
setRTS(s, false);
flush(s);

t0 = tic; sawLink = false; sawNoAck = false; sawBad = 0;
while toc(t0) < 25
    if s.NumBytesAvailable > 0
        line = strtrim(readline(s));
        if line == "", continue; end
        say(line);
        if contains(line, "[uno] link up"), sawLink = true; end
        if contains(line, "[uno] no ack"),  sawNoAck = true; end
        if contains(line, "[uno] bad checksum"), sawBad = sawBad + 1; end
    else
        pause(0.05);
    end
end
clear s

say("------------------------------------------");
if sawLink && ~sawNoAck
    say("RESULT: link works both ways (Uno -> ESP32 and ESP32 -> Uno).");
elseif sawLink && sawNoAck
    say("RESULT: Uno -> ESP32 works, ESP32 -> Uno does not. Check P17 -> Uno D0.");
else
    say("RESULT: no link. Check Uno D1 -> 1k -> P16, the 2k to GND, GND to GND, and that the Uno sketch is running.");
end
if sawBad > 0
    say(sprintf("%d bad checksum lines: loose wire or noise on P16.", sawBad));
end
end

function cli = findCli()
cands = {
    fullfile(getenv('LOCALAPPDATA'), 'Programs', 'Arduino IDE', 'resources', 'app', 'lib', 'backend', 'resources', 'arduino-cli.exe')
    fullfile(getenv('ProgramFiles'), 'Arduino IDE', 'resources', 'app', 'lib', 'backend', 'resources', 'arduino-cli.exe')
    };
cli = "";
for k = 1:numel(cands)
    if isfile(cands{k}), cli = string(cands{k}); return; end
end
for root = {fullfile(getenv('LOCALAPPDATA'), 'Programs', 'Arduino IDE'), fullfile(getenv('ProgramFiles'), 'Arduino IDE')}
    f = dir(fullfile(root{1}, '**', 'arduino-cli.exe'));
    if ~isempty(f), cli = string(fullfile(f(1).folder, f(1).name)); return; end
end
[st, out] = system('where arduino-cli');
if st == 0, cli = string(strtrim(extractBefore(string(out) + newline, newline))); end
end
