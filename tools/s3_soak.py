#!/usr/bin/env python3
"""Кусок долгого прогона (задача 56): python tools/s3_soak.py <номер> [секунды]. Свой лог, чтобы чужие запуски не мешались."""
import pathlib, subprocess, sys
from godot import ROOT, Lock, exe

n = sys.argv[1]
secs = sys.argv[2] if len(sys.argv) > 2 else '180'
log = ROOT / f'.agents/team1/tmp/soak_{n}.log'
with Lock():
    try:
        code = subprocess.run([exe(), '--path', str(ROOT), '--log-file', str(log), '--windowed', '--resolution', '1280x720',
            '-s', 'res://tools/s3_soak.gd', '--', n, secs], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=int(secs) + 180).returncode
    except subprocess.TimeoutExpired:
        code = 124
lines = log.read_text(encoding='utf-8', errors='replace').splitlines()
errors = [i for i, l in enumerate(lines) if 'ERROR' in l]
print('код', code, ' строк с ERROR:', len(errors))
kinds = {}
for i in errors:
    key = lines[i].strip() + ' | ' + (lines[i + 1].strip() if i + 1 < len(lines) else '')
    kinds[key] = kinds.get(key, 0) + 1
for k, c in sorted(kinds.items(), key=lambda x: -x[1])[:25]:
    print(c, 'x', k[:260])
for l in lines:
    if l.startswith(('ПАМЯТЬ', 'логика', 'шаг физики', 'действия:', 'скачки', 'системы')):
        print(l)
