import sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import godot
with godot.Lock():
    code, out = godot.run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/team3/a3_line.gd'], 300)
print('\n'.join(out[-30:])); print('код', code)
