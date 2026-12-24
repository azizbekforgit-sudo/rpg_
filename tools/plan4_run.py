"""Любой скрипт tools/*.gd в окне: python tools/plan4_run.py <скрипт без .gd> <секунд> [аргументы]"""
import os, sys, threading
from godot import LOCK, Lock, run
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
done = threading.Event()
def keep():
    while not done.wait(60): os.utime(LOCK)
with Lock():
    threading.Thread(target=keep, daemon=True).start()
    c, o = run(['--headless', '--import'], 600)
    bad = [l for l in o if 'SCRIPT ERROR' in l or 'Parse Error' in l]
    if bad: print('\n'.join(bad)); done.set()
    else:
        c, o = run(['--windowed', '--resolution', '1280x720', '-s', f'res://tools/{sys.argv[1]}.gd', '--', *sys.argv[3:]], int(sys.argv[2])); done.set()
        print('\n'.join(o[-120:])); print('код', c)
