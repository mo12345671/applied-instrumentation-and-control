function [result, uid, frameErr] = rfid_decoder(D0, D1)
persistent buf n idle
CORRECT_CODE = 2650455841;
if isempty(n)
    buf = zeros(1, 34); n = 0; idle = 0;
end
result = 0; uid = 0; frameErr = 0;

if D0 > 0.5 || D1 > 0.5
    n = n + 1;
    buf(n) = double(D1 > 0.5);
    idle = 0;
    if n == 34
        evenOk = mod(sum(buf(1:17)), 2) == 0;
        oddOk = mod(sum(buf(18:34)), 2) == 1;
        v = 0;
        for k = 2:33
            v = v*2 + buf(k);
        end
        uid = v;
        if evenOk && oddOk
            if v == CORRECT_CODE
                result = 1;
            else
                result = 2;
            end
        else
            frameErr = 1;
        end
        n = 0;
    end
else
    idle = idle + 1;
    if n > 0 && idle > 10
        n = 0;
    end
end
end
