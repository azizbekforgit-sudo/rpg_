"""Прохождение главы 1 со снимками: python tools/s4_walk.py (окно 1280x720, несколько минут)."""
import os, sys, threading
from godot import LOCK, Lock, run

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
done = threading.Event()


def keep_lock():  # прогон длиннее 400 с: не даём замку «протухнуть»
    while not done.wait(60):
        os.utime(LOCK)


with Lock():
    threading.Thread(target=keep_lock, daemon=True).start()
    code, out = run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/%s.gd' % (sys.argv[1] if len(sys.argv) > 1 else 's4_walk'), '--', *sys.argv[2:]], 900)
    done.set()
print('\n'.join([l for l in out if 'ERROR' in l or 'at:' in l][:20]))
print('код', code)
