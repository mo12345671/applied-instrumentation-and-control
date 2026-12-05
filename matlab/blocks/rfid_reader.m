function [D0, D1, busy] = rfid_reader(card)
persistent frame idx
UID_OK = 2650455841;
UID_OTHER = 305419896;
if isempty(idx)
    idx = 0; frame = zeros(1, 34);
end
D0 = 0; D1 = 0;
if idx == 0 && card > 0
    if card == 2
        frame = wiegand34(UID_OTHER);
    else
        frame = wiegand34(UID_OK);
    end
    if card == 3
        frame(10) = 1 - frame(10);
    end
    idx = 1;
end
if idx > 0
    if frame(idx) == 1
        D1 = 1;
    else
        D0 = 1;
    end
    idx = idx + 1;
    if idx > 34
        idx = 0;
    end
end
busy = double(idx > 0);
end

function f = wiegand34(uid)
bits = zeros(1, 32);
v = uid;
for k = 32:-1:1
    bits(k) = mod(v, 2);
    v = floor(v / 2);
end
pe = mod(sum(bits(1:16)), 2);
po = 1 - mod(sum(bits(17:32)), 2);
f = [pe bits po];
end
