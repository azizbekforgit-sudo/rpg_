#!/usr/bin/env python3
"""Сирена: два тона по 0.3 с (в такт мигалкам, Extras.flashAt). Свой звук → assets/sounds/siren.wav."""
import math, pathlib, struct, wave

RATE = 44100
out = pathlib.Path(__file__).resolve().parents[1] / 'assets/sounds/siren.wav'
frames = bytearray()
phase = 0.0
for i in range(int(RATE * 0.6)):
    freq = 660.0 if i < RATE * 0.3 else 880.0
    phase += 2 * math.pi * freq / RATE
    # немного второй и третьей гармоники, чтобы звучало рупором
    v = math.sin(phase) + 0.35 * math.sin(2 * phase) + 0.2 * math.sin(3 * phase)
    frames += struct.pack('<h', int(v / 1.55 * 0.55 * 32767))
with wave.open(str(out), 'wb') as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(bytes(frames))
print(out, len(frames) // 2)
