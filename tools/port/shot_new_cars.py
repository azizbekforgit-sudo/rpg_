#!/usr/bin/env python3
"""Снимки новых машин. Та же очередь на Godot, что и у tools/godot.py."""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import godot

with godot.Lock():
    code, out = godot.run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/port/shot_new_cars.gd'], 300)
print('\n'.join(out[-30:]))
raise SystemExit(code)
