#!/usr/bin/env python3
"""Раскадровка S3 через общую очередь Godot: python tools/s3_shot.py <скрипт.gd> <имя снимка>"""
import os, sys
from godot import Lock, run

with Lock():
    code, out = run(['--windowed', '--resolution', os.environ.get('S3_RES', '1280x720'), '-s', 'res://tools/' + sys.argv[1], '--', *sys.argv[2:]], 300)
print('\n'.join(out[-400:])); print('код', code); raise SystemExit(code)
