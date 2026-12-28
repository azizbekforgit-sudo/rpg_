"""python tools/work/build/view.py имя ступень x y z sx sy sz [night|far]: один снимок площадки в docs/work/pics (маленькая сцена, не игра)"""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2])); import godot
with godot.Lock():
    godot.run(['--headless', '--import'], 600)
    code, out = godot.run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/work/build/view.gd', '--', *sys.argv[1:]], 150)
print('\n'.join(l for l in out if 'СНИМОК' in l or 'ERROR' in l or l.strip().startswith('at:'))[:3000], code)
