#!/usr/bin/env python3
"""Делает звуки S4 в assets/sounds из шума и простых тонов (ничего не скачано). Музыки нет."""
import math, pathlib, random, struct, wave
RATE = 22050
OUT = pathlib.Path(__file__).resolve().parents[1] / 'assets/sounds'
random.seed(4)

def save(name, samples):
    with wave.open(str(OUT / f'{name}.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, s)) * 30000)) for s in samples))

def noise(seconds, smooth):
    out, last = [], 0.0
    for _ in range(int(seconds * RATE)):
        last += (random.uniform(-1, 1) - last) * smooth
        out.append(last)
    return out

def fade(samples, k):
    return [s * math.exp(-k * i / RATE) for i, s in enumerate(samples)]

def tone(f, seconds, k):
    return fade([math.sin(2 * math.pi * f * i / RATE) for i in range(int(seconds * RATE))], k)

save('step', fade([s * 1.6 for s in noise(0.12, 0.12)], 45))
save('swing', [s * math.sin(math.pi * i / (0.18 * RATE)) * 0.8 for i, s in enumerate(noise(0.18, 0.25))])
save('hit', [a * 1.8 + b * 0.7 for a, b in zip(fade(noise(0.18, 0.18), 22), tone(90, 0.18, 18))])
save('block', [a * 0.8 + b * 0.5 for a, b in zip(fade(noise(0.1, 0.6), 50), tone(320, 0.1, 35))])
save('money', [s * 0.5 for s in tone(988, 0.09, 12) + tone(1319, 0.3, 9)])
# гул города: ровный низкий шум 8 с; конец переходит в начало
hum = noise(8.5, 0.03)
n, cross = int(8 * RATE), int(0.5 * RATE)
for i in range(cross):
    k = i / cross
    hum[i] = hum[i] * k + hum[n + i] * (1 - k)
save('city', [s * 1.5 for s in hum[:n]])
print('OK')
