function [Tamb, hum, daylight, irRoom, irHall, gasLeak, flame, rainRaw, rfid, pin, door, winC, armCmd, sp, fireReset, lightMode, dimLevel] = scenario(t, live)
coder.extrinsic('sh_mqtt', 'sh_keypad');
tt = mod(t, 300);

if tt < 40
    Tamb = 27;
elseif tt < 140
    Tamb = 35;
elseif tt < 195
    Tamb = 18;
elseif tt < 250
    Tamb = 60;
else
    Tamb = 26;
end
hum = 50 + 8*sin(2*pi*tt/200);

if tt >= 100 && tt < 170
    daylight = 8;
else
    daylight = 60 + 30*sin(2*pi*tt/120);
end
irRoom = double((tt >= 20 && tt < 110) || (tt >= 150 && tt < 230));
lightMode = 0;
dimLevel = 50;
if tt >= 230 && tt < 245
    lightMode = 1;
end

pin = 0; rfid = 0; armCmd = 0;
if ev(tt, 5) || ev(tt, 6) || ev(tt, 7)
    pin = 2;
end
if ev(tt, 15)
    rfid = 1;
end
if ev(tt, 36)
    rfid = 1;
end
if ev(tt, 100)
    rfid = 2;
end
if ev(tt, 120)
    rfid = 3;
end
if ev(tt, 55)
    armCmd = 1;
end
if ev(tt, 70)
    armCmd = 2;
end
irHall = double(tt >= 62 && tt < 64);
door = double(tt >= 42 && tt < 46);
winC = 0;

gasLeak = 0;
if tt >= 115 && tt < 150
    gasLeak = 100;
end
flame = double(tt >= 160 && tt < 165);
fireReset = double(ev(tt, 162) || ev(tt, 185));

rainRaw = 3900;
if tt >= 255 && tt < 285
    rainRaw = 1500;
end

sp = 25;

if live > 1.5
    pin = 0; rfid = 0; armCmd = 0; door = 0; irHall = 0;
    gasLeak = 0; flame = 0; fireReset = 0;
    k = zeros(1, 6);
    k = sh_keypad('get');
    pin = k(1);
    armCmd = k(2);
    rfid = k(3);
    door = k(4);
    irHall = k(5);
    fireReset = k(6);
elseif live > 0.5
    c = zeros(1, 6);
    c = sh_mqtt('get');
    if c(1) > 0, sp = c(1); end
    if c(2) >= 0, lightMode = c(2); dimLevel = c(3); end
    if c(4) > 0, pin = c(4); end
    if c(5) > 0, armCmd = c(5); end
    if c(6) > 0, fireReset = 1; end
end
end

function y = ev(tt, te)
y = abs(tt - te) < 0.05;
end
