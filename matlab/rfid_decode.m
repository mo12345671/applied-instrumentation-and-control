function [uidHex, ok, reason] = rfid_decode(bits)

if ischar(bits) || isstring(bits)
    bits = char(bits) - '0';
end
bits = double(bits(:)');
uidHex = "";
ok = false;

if numel(bits) ~= 34 || any(bits ~= 0 & bits ~= 1)
    reason = sprintf("frame has %d bits, expected 34", numel(bits));
    return
end
if mod(sum(bits(1:17)), 2) ~= 0
    reason = "even parity error (first half)";
    return
end
if mod(sum(bits(18:34)), 2) ~= 1
    reason = "odd parity error (second half)";
    return
end
uid = sum(bits(2:33) .* 2.^(31:-1:0));
uidHex = string(dec2hex(uid, 8));
ok = true;
reason = "";
end
