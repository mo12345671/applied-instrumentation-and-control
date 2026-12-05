function install_cp210x_driver()

d = fullfile(getenv('USERPROFILE'), 'Downloads', 'cp210x');
if ~isfolder(d), mkdir(d); end
z = fullfile(d, 'CP210x_Universal_Windows_Driver.zip');

fprintf('Downloading the CP210x driver from silabs.com...\n');
websave(z, 'https://www.silabs.com/documents/public/software/CP210x_Universal_Windows_Driver.zip');
fprintf('Unzipping...\n');
unzip(z, d);

inf = dir(fullfile(d, '**', 'silabser.inf'));
if isempty(inf)
    error('silabser.inf not found in %s. The download may not be the driver ZIP.', d);
end
infPath = fullfile(inf(1).folder, inf(1).name);
fprintf('Driver file: %s\n', infPath);

fprintf('Installing. Click YES on the Windows permission prompt...\n');
args = sprintf('/c pnputil /add-driver "%s" /install & pnputil /scan-devices & timeout /t 4', infPath);
cmd = sprintf('powershell -NoProfile -Command "Start-Process cmd -ArgumentList ''%s'' -Verb RunAs -Wait"', ...
    strrep(args, '"', '\"'));
status = system(cmd);
if status ~= 0
    warning('The install did not run. Was the permission prompt answered with No?');
end

pause(3);
ports = serialportlist("all");
if isempty(ports)
    fprintf('No COM ports yet. Unplug the ESP32, plug it back in, then run: serialportlist("all")\n');
else
    fprintf('COM ports now: %s\n', strjoin(ports, ', '));
end
end
