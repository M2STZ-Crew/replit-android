"""Makes the tone under the SOS button: hold_tone.wav OUT

It climbs two octaves (G3 to G5) over the two seconds of the hold, darker and
softer at first, and ends in two bells as the camera opens. Whoever lets go
early hears it stop. One file, so that the bells come exactly at the end.
"""
import math, struct, sys, wave

RATE = 22050
HOLD = 2.0            # kSosHold
LOW, HIGH = 196.0, 784.0
TAIL = 0.55

n_hold = int(RATE * HOLD)
n_all = int(RATE * (HOLD + TAIL))
out = [0.0] * n_all

def ramp(a, b, x):    # exponential, as a Web Audio ramp
    return a * (b / a) ** x

# --- the climb: a saw, a triangle a hair sharp and a sine an octave up,
#     built from their partials so nothing folds back from above Nyquist
saw = tri = sine = 0.0
lp1 = lp2 = 0.0
for i in range(n_hold + int(RATE * 0.06)):
    x = min(1.0, i / n_hold)
    f = ramp(LOW, HIGH, x)
    saw += f / RATE
    tri += f * 1.003 / RATE
    sine += f * 2 / RATE
    s = 0.0
    k = 1
    while k * f < 9000 and k <= 40:
        s += math.sin(2 * math.pi * k * saw) / k
        k += 1
    s *= 2 / math.pi
    t = 0.0
    k = 1
    while k * f < 9000 and k <= 15:
        t += (-1) ** ((k - 1) // 2) * math.sin(2 * math.pi * k * tri) / (k * k)
        k += 2
    t *= 8 / math.pi ** 2
    v = 0.55 * s + 0.8 * t + 0.55 * math.sin(2 * math.pi * sine)
    # two poles, opening from 900 to 3800 Hz
    a = 1 - math.exp(-2 * math.pi * ramp(900, 3800, x) / RATE)
    lp1 += a * (v - lp1)
    lp2 += a * (lp1 - lp2)
    sec = i / RATE
    gain = 0.09 * min(1.0, sec / 0.12) ** 1.5 if sec < 0.12 else 0.09 + 0.11 * (sec - 0.12) / (HOLD - 0.12)
    if i >= n_hold:   # it gives way to the bells
        gain = 0.2 * max(0.0, 1 - (i - n_hold) / (RATE * 0.06))
    out[i] += gain * lp2

# --- the bells: G5, then D6
for f, at in ((784.0, 0.0), (1174.7, 0.09)):
    start = n_hold + int(RATE * at)
    for i in range(int(RATE * 0.45)):
        if start + i >= n_all:
            break
        sec = i / RATE
        env = min(1.0, sec / 0.008) * math.exp(-sec / 0.11)
        out[start + i] += 0.26 * env * (
            math.sin(2 * math.pi * f * sec)
            + 0.35 * math.sin(2 * math.pi * 2 * f * sec) * math.exp(-sec / 0.05)
            + 0.12 * math.sin(2 * math.pi * 3 * f * sec) * math.exp(-sec / 0.03))

peak = max(abs(v) for v in out)
scale = 0.72 / peak
for i in range(int(RATE * 0.02)):      # no click at the very end
    out[n_all - 1 - i] *= i / (RATE * 0.02)
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, v * scale)) * 32767)) for v in out))
print('peak before', round(peak, 3), 'seconds', round(n_all / RATE, 3))
