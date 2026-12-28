#!/usr/bin/env python3
"""Три снимка участка отдельно от игры, через общую очередь Godot: docs/work/pics/police_1..3.png"""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
import godot

with godot.Lock():
    godot.run(["--headless", "--import"], 600)
    code, out = godot.run(["--windowed", "--resolution", "1280x720", "-s", "res://tools/work/police/view.gd"], 120)
print("\n".join(l for l in out if "ERROR" in l or "error" in l or l.strip().startswith("at:"))[-3000:], "код", code)
