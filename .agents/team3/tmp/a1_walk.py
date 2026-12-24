import sys; sys.path.insert(0, 'tools'); import godot
with godot.Lock():
    godot.run(['--headless', '--import'], 900)
    code, out = godot.run(['--windowed', '--resolution', '1280x720', '-s', 'res://.agents/team3/tmp/a1_walk.gd'], 600)
print('\n'.join(out[-40:])); print('код', code)
