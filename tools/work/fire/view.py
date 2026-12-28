#!/usr/bin/env python3
"""Снимки части (правило 2 плана: не больше трёх): python tools/work/fire/view.py имя x,y,z tx,ty,tz ..."""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
import godot
with godot.Lock():
    godot.run(['--headless', '--import'], 600)
    code, out = godot.run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/work/fire/view.gd', '--', *sys.argv[1:]], 60)
print('\n'.join(out[-25:]), code)
