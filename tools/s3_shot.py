#!/usr/bin/env python3
"""Раскадровка S3 через общую очередь Godot: python tools/s3_shot.py <скрипт.gd> <имя снимка>"""
import sys
from godot import Lock, run

with Lock():
    code, out = run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/' + sys.argv[1], '--', *sys.argv[2:]], 300)
print('\n'.join(out[-40:])); print('код', code); raise SystemExit(code)
