#!/usr/bin/env python3
"""Замер памяти (задача 59): python tools/s3_mem.py <метка> <секунды> [драйвер]"""
import subprocess, sys
from godot import ROOT, Lock, exe

tag, secs = sys.argv[1], sys.argv[2]
extra = ['--rendering-driver', sys.argv[3]] if len(sys.argv) > 3 else []
log = ROOT / f'.agents/team1/tmp/mem_{tag}.log'
with Lock():
    try:
        code = subprocess.run([exe(), '--path', str(ROOT), '--log-file', str(log), '--windowed', '--resolution', '1280x720', *extra,
            '-s', 'res://tools/s3_mem.gd', '--', secs], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=int(secs) + 220).returncode
    except subprocess.TimeoutExpired:
        code = 124
for l in log.read_text(encoding='utf-8', errors='replace').splitlines():
    if l.startswith(('ЗАМЕР', 'СЕТКИ', 'трафик', 'D3D12', 'Vulkan')) or 'SCRIPT ERROR' in l:
        print(l[:200])
print('код', code)
