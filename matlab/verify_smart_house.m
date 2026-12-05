function results = verify_smart_house()

here = fileparts(mfilename('fullpath'));
cd(here);
mdl = 'smart_house_sim';
if ~bdIsLoaded(mdl), load_system(mdl); end
assignin('base', 'SH_LIVE', 0);
set_param(mdl, 'StopTime', '300', 'EnablePacing', 'off');
out = sim(mdl);

C = out.climate;  L = out.lighting;  S = out.security;  F = out.fire;  W = out.windows;
at = @(ts, col, t) ts.Data(find(ts.Time <= t + 1e-9, 1, 'last'), col);
win = @(ts, col, t1, t2) ts.Data(ts.Time >= t1 & ts.Time <= t2, col);
first = @(ts, col, cond, t1) ts.Time(find(ts.Time >= t1 & cond(ts.Data(:, col)), 1));

r = {};

t = first(C, 4, @(x) x > 0, 0);
r = addr(r, 'A1.1', 'Fan starts above setpoint + 0.5 C', ~isempty(t) && at(C,1,t) > 25.4, sprintf('fan on at %.1f s, T = %.1f C', t, at(C,1,t)));
r = addr(r, 'A1.2', 'Fan speed rises with temperature error', max(win(C,4,40,140)) > 60, sprintf('max fan %.0f %% during hot spell', max(win(C,4,40,140))));
r = addr(r, 'A1.3', 'Heater turns on in the cold spell', max(win(C,5,140,195)) > 0, sprintf('max heater %.0f %%', max(win(C,5,140,195))));
t = first(C, 6, @(x) x > 0.5, 195);
r = addr(r, 'A1.4', 'Over-temperature cuts the heater and runs fan at 100 %', ~isempty(t) && all(win(C,5,t,t+5) == 0) && all(win(C,4,t,t+5) == 100), sprintf('over-temp at %.1f s, T = %.1f C', t, at(C,1,t)));

r = addr(r, 'A2.1', 'Lamp off when nobody is in the room', all(win(L,3,0,19.9) == 0), 'lamp 0 % from 0 to 20 s');
r = addr(r, 'A2.2', 'Lamp on when occupied and dark', at(L,3,130) > 50, sprintf('lamp %.0f %% at 130 s (dusk)', at(L,3,130)));
e = mean(abs(win(L,2,115,138) - 60));
r = addr(r, 'A2.3', 'Closed loop holds light level near target (60 %)', e < 5, sprintf('mean error %.1f %% over 115-138 s', e));
t = first(L, 4, @(x) x < 0.5, 110);
r = addr(r, 'A2.4', 'Lamp switches off after the no-motion timeout', ~isempty(t) && at(L,3,t+0.5) == 0, sprintf('room empty at %.1f s (last motion 110 s)', t));
r = addr(r, 'A2.5', 'Manual ON overrides automatic control', at(L,3,240) == 100, sprintf('lamp %.0f %% at 240 s', at(L,3,240)));

r = addr(r, 'A3.1', 'Three wrong PINs start a 30 s lockout with alarm', at(S,4,8) > 25 && at(S,5,8) > 0.5, sprintf('lockout %.0f s left at 8 s', at(S,4,8)));
tA = first(S, 10, @(x) x == 1, 15);
r = addr(r, 'A3.2', 'Valid card rejected during lockout', ~isempty(tA) && tA < 30 && at(S,1,tA + 0.2) == 1, sprintf('code matched at %.1f s but lockout kept the door locked', tA));
tB = first(S, 10, @(x) x == 1, 36);
r = addr(r, 'A3.3', 'Valid card unlocks the door', ~isempty(tB) && at(S,1,tB + 0.2) == 0, sprintf('code matched at %.1f s, door unlocked', tB));
nb = sum(win(S,8,36,tB)) + sum(win(S,9,36,tB));
bits = win(S,9,36,tB)';  bits = bits(win(S,8,36,tB)' + win(S,9,36,tB)' > 0);
r = addr(r, 'A3.7', 'ESP32 sends the card code as a 34-bit 0/1 frame', nb == 34, sprintf('%d pulses: %s', nb, char(bits + '0')));
r = addr(r, 'A3.8', 'MATLAB rebuilds the code and matches the correct code', at(S,12,tB) == 2650455841, sprintf('decoded %s = correct code', dec2hex(at(S,12,tB), 8)));
tC = first(S, 10, @(x) x == 2, 100);
r = addr(r, 'A3.9', 'Unknown card rejected by the code comparison', ~isempty(tC) && at(S,1,tC + 0.2) == 1 && at(S,6,tC + 0.2) == 1, sprintf('decoded %s at %.1f s, rejected, failed attempts = 1', dec2hex(at(S,12,tC), 8), tC));
tD = first(S, 11, @(x) x == 1, 120);
r = addr(r, 'A3.10', 'Corrupted frame rejected by the parity check', ~isempty(tD) && at(S,1,tD + 0.2) == 1 && at(S,10,tD) == 0, sprintf('parity error at %.1f s, no decision sent', tD));
t = first(S, 1, @(x) x > 0.5, 41);
r = addr(r, 'A3.4', 'Auto re-lock 5 s after the door closes', ~isempty(t) && abs(t - 51) < 0.5, sprintf('door closed 46 s, re-locked at %.1f s', t));
r = addr(r, 'A3.5', 'Intrusion alarm while armed', at(S,2,60) == 1 && at(S,3,63) == 1, 'armed at 55 s, intrusion at 62 s');
r = addr(r, 'A3.6', 'Disarm with the correct PIN clears the alarm', at(S,2,71) == 0 && at(S,3,71) == 0, 'disarmed at 70 s');

t1 = first(F, 2, @(x) x == 1, 0);  t2 = first(F, 2, @(x) x == 2, 0);
r = addr(r, 'B3.1', 'Gas warning before full alarm', ~isempty(t1) && ~isempty(t2) && t1 < t2, sprintf('warning %.1f s, alarm %.1f s', t1, t2));
r = addr(r, 'B3.2', 'Alarm closes the gas valve', at(F,3,t2) == 1, sprintf('valve closed at %.1f s', t2));
r = addr(r, 'B3.3', 'Door unlocked during fire alarm', at(S,1,t2 + 1) == 0, 'door unlocked for evacuation');
r = addr(r, 'B3.4', 'Reset refused while the flame is present', at(F,2,163) == 2, 'reset at 162 s refused');
r = addr(r, 'B3.5', 'Reset accepted once readings are safe', at(F,2,186) == 0, sprintf('reset at 185 s accepted, gas %.0f', at(F,1,185)));
ok7 = ~isempty(t1) && at(F,6,t1+0.2) == 1 && at(C,4,t1+0.2) == 100 && at(C,5,t1+0.2) == 0;
r = addr(r, 'B3.7', 'Gas warning runs the climate fan as exhaust at 100 %', ok7, sprintf('exhaust on at %.1f s, fan %.0f %%, heater off', t1, at(C,4,t1+0.2)));
ok8 = at(F,6,186.5) == 0;
r = addr(r, 'B3.8', 'Climate control gets the fan back after reset', ok8, 'exhaust off after the 185 s reset');
g5 = at(F,1,t2+5);  gMax = max(win(F,1,t2+5,t2+20));
r = addr(r, 'B3.6', 'Closing the valve stops the gas rising', gMax < g5 + 50, sprintf('gas %.0f at %.0f s, max %.0f over the next 15 s', g5, t2+5, gMax));

r = addr(r, 'B4.1', 'Window opens for ventilation above 30 C', max(win(W,1,40,140)) == 100, sprintf('window fully open by %.1f s', first(W,1,@(x) x >= 100, 40)));
r = addr(r, 'B4.2', 'Fire alarm opens the window and blinds', at(W,1,t2+6) == 100 && at(W,2,t2+3) == 0, 'evacuation opening');
r = addr(r, 'B4.3', 'Rain closes the window', at(W,1,262) == 0, 'closed by 262 s (rain from 255 s)');
wsClosed = W.Data(:, 6) == 1;  wsOpen = W.Data(:, 6) == 2;
r = addr(r, 'B4.5', 'Closed only on the closed switch, open only after the full opening time', ...
    any(wsOpen) && all(W.Data(wsClosed, 1) <= 0.5) && all(W.Data(wsOpen, 1) >= 99.5), ...
    'state "closed" only at 0 %, "open" only when the window has reached 100 %');
tOpen = first(W, 6, @(x) x == 2, 40); tStart = first(W, 6, @(x) x == 3, 40);
r = addr(r, 'B4.6', 'Opening stops after the set opening time (no open switch)', ~isempty(tOpen) && ~isempty(tStart) && at(W,5,tOpen) == 0 && abs((tOpen - tStart) - 5.2) <= 0.25, ...
    sprintf('opening at %.1f s, motor stopped at %.1f s (%.1f s run)', tStart, tOpen, tOpen - tStart));
r = addr(r, 'B4.4', 'Glare closes the blinds', max(win(W,2,20,40)) >= 70, sprintf('blinds %.0f %% at peak daylight', max(win(W,2,20,40))));

results = cell2table(r, 'VariableNames', {'ID', 'Requirement', 'Pass', 'Evidence'});
disp(results);
fprintf('%d of %d checks passed\n', sum(results.Pass), height(results));
writetable(results, fullfile(here, 'verification.csv'));

fdir = fullfile(here, 'figures');
if ~isfolder(fdir), mkdir(fdir); end

f = figure('Name', 'A1 Climate', 'Color', 'w', 'Position', [80 80 900 620]);
tiledlayout(3, 1, 'TileSpacing', 'compact');
nexttile; plot(C.Time, C.Data(:, [1 2 3]), 'LineWidth', 1.3); grid on;
ylabel('°C'); legend('Room (DHT22)', 'Setpoint', 'Outside', 'Location', 'best'); title('A1 Climate control');
nexttile; stairs(C.Time, C.Data(:, [4 5]), 'LineWidth', 1.3); grid on; ylabel('%'); legend('Fan', 'Heater (LED)', 'Location', 'best');
nexttile; stairs(C.Time, C.Data(:, 6), 'LineWidth', 1.3); grid on; ylim([-0.1 1.1]); ylabel('Over-temp'); xlabel('Time (s)');
save1(f, fdir, 'A1_climate');

f = figure('Name', 'A2 Lighting', 'Color', 'w', 'Position', [100 100 900 520]);
tiledlayout(2, 1, 'TileSpacing', 'compact');
nexttile; plot(L.Time, L.Data(:, [1 2 3]), 'LineWidth', 1.3); yline(60, ':', 'Target'); yline(35, ':', 'Dark');
grid on; ylabel('%'); legend('Daylight', 'LDR reading', 'Lamp PWM', 'Location', 'best'); title('A2 Smart lighting');
nexttile; stairs(L.Time, L.Data(:, [4 5]), 'LineWidth', 1.3); grid on; ylabel('State'); xlabel('Time (s)');
legend('Occupied (IR)', 'Mode (0 auto, 1 on)', 'Location', 'best');
save1(f, fdir, 'A2_lighting');

f = figure('Name', 'A3 Security', 'Color', 'w', 'Position', [120 120 900 620]);
tiledlayout(3, 1, 'TileSpacing', 'compact');
nexttile; stairs(S.Time, S.Data(:, [1 2 3 5]) + [0 0.02 0.04 0.06], 'LineWidth', 1.3); grid on; ylim([-0.1 1.2]);
legend('Locked', 'Armed', 'Intrusion', 'Alarm', 'Location', 'best'); title('A3 Security and access');
nexttile; plot(S.Time, S.Data(:, 4), 'LineWidth', 1.3); grid on; ylabel('Lockout (s)');
nexttile; plot(S.Time, S.Data(:, 7), 'LineWidth', 1.3); grid on; ylabel('Lock servo (deg)'); xlabel('Time (s)');
save1(f, fdir, 'A3_security');

f = figure('Name', 'A3 RFID frame', 'Color', 'w', 'Position', [130 130 1000 560]);
tiledlayout(2, 1, 'TileSpacing', 'compact');
nexttile;
sel = S.Time >= 35.8 & S.Time <= tB + 0.3;
stairs(S.Time(sel), S.Data(sel, 8) + 1.5, 'LineWidth', 1.3); hold on;
stairs(S.Time(sel), S.Data(sel, 9), 'LineWidth', 1.3);
yticks([0 1 1.5 2.5]); yticklabels({'D1 low', 'D1 pulse = 1', 'D0 low', 'D0 pulse = 0'});
grid on; ylim([-0.3 2.8]);
title(sprintf('RFID frame sent by the ESP32 (34 bits, one per 0.1 s): %s', char(bits + '0')));
nexttile;
stem(1:34, bits, 'filled', 'LineWidth', 1.2); grid on; xlim([0 35]); ylim([-0.2 1.3]);
xticks([1 2 9 17 18 25 33 34]);
xlabel('Bit number (1 = even parity, 2-33 = card code, 34 = odd parity)'); ylabel('Bit');
title(sprintf('Decoded by MATLAB: %s, matches the correct code, access granted', dec2hex(at(S,12,tB), 8)));
save1(f, fdir, 'A3_rfid_frame');

f = figure('Name', 'B3 Fire and gas', 'Color', 'w', 'Position', [140 140 900 520]);
tiledlayout(2, 1, 'TileSpacing', 'compact');
nexttile; plot(F.Time, F.Data(:, 1), 'LineWidth', 1.3); yline(1500, ':', 'Warning'); yline(2500, ':', 'Alarm');
grid on; ylabel('MQ-135 (ADC)'); title('B3 Fire and gas safety');
nexttile; stairs(F.Time, [F.Data(:, 2), F.Data(:, 3) + 0.03, F.Data(:, 4) + 0.06, F.Data(:, 6) + 0.09], 'LineWidth', 1.3); grid on;
legend('Stage (0/1/2)', 'Valve closed', 'Flame', 'Exhaust (climate fan)', 'Location', 'best'); xlabel('Time (s)');
save1(f, fdir, 'B3_fire_gas');

f = figure('Name', 'B4 Windows', 'Color', 'w', 'Position', [160 160 900 520]);
tiledlayout(2, 1, 'TileSpacing', 'compact');
nexttile; plot(W.Time, W.Data(:, [1 2]), 'LineWidth', 1.3); grid on; ylabel('%');
legend('Window position', 'Blinds closed', 'Location', 'best'); title('B4 Windows and blinds');
nexttile; stairs(W.Time, [W.Data(:, 3), W.Data(:, 4) + 0.03, F.Data(:, 2) / 2 + 0.06], 'LineWidth', 1.3); grid on;
ylim([-0.1 1.2]); legend('Raining', 'Ventilation', 'Fire alarm', 'Location', 'best'); xlabel('Time (s)');
save1(f, fdir, 'B4_windows');
fprintf('Figures saved in %s\n', fdir);
end

function save1(f, fdir, name)
exportgraphics(f, fullfile(fdir, [name '.png']), 'Resolution', 200);
end

function r = addr(r, id, req, ok, ev)
ok = ~isempty(ok) && all(logical(ok(:)));
r = [r; {id, req, ok, ev}];
end
