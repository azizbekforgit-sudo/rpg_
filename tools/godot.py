#!/usr/bin/env python3
"""Запуск Godot для агентов. Очередь одна на всех: пока работает один, остальные ждут (память 16 ГБ).
  python tools/godot.py import                 обновить импорт и имена классов
  python tools/godot.py test [часть имени]     тесты tests/test_*.gd без окна
  python tools/godot.py shot <имя> [--at x,y,z] [--look x,y,z] [--do "move_forward:3 interact:0.2 wait:1"] [--quality phone]
        настоящая игра на видеокарте, снимок docs/proof/<имя>.png. Открой его через Read и ПОСМОТРИ
Путь к Godot: переменная GODOT или .agents/godot_path.txt"""
import os, pathlib, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[1]; SAVED = ROOT / '.agents/godot_path.txt'; LOCK = ROOT / '.agents/godot.lock'

def find():
    c = [os.environ.get('GODOT', ''), SAVED.read_text(encoding='utf-8').strip() if SAVED.exists() else '', shutil.which('godot') or '']
    for x in c:
        if x and pathlib.Path(x).is_file(): return x
    home = pathlib.Path.home(); best = []
    for base in (home / 'Downloads', home / 'Desktop', pathlib.Path('C:/Godot'), pathlib.Path('C:/Program Files'), pathlib.Path('D:/')):
        for pat in ('Godot_v4*.exe', '*/Godot_v4*.exe', '*/*/Godot_v4*.exe'):
            try: best += [p for p in base.glob(pat) if p.is_file() and 'mono' not in p.name]
            except OSError: pass
    best.sort(key=lambda p: ('4.8' in p.name, 'console' not in p.name), reverse=True)
    return str(best[0]) if best else None

def exe():
    p = find()
    if not p: raise SystemExit('СТОП: не нашёл Godot. Запиши полный путь к Godot_v4.8-stable_win64.exe в .agents/godot_path.txt')
    SAVED.parent.mkdir(exist_ok=True); SAVED.write_text(p, encoding='utf-8'); return p

class Lock:
    def __enter__(self):
        end = time.time() + 900
        while time.time() < end:
            try: os.close(os.open(LOCK, os.O_CREAT | os.O_EXCL)); return
            except (FileExistsError, PermissionError):
                try:
                    if time.time() - LOCK.stat().st_mtime > 400: LOCK.unlink()
                except OSError: pass
                time.sleep(2)
        raise SystemExit('Godot занят 15 минут, повтори')
    def __exit__(self, *_):
        try: LOCK.unlink()
        except OSError: pass

def run(args, limit):
    log = ROOT / '.agents/godot.log'
    try: code = subprocess.run([exe(), '--path', str(ROOT), '--log-file', str(log), *args], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=limit).returncode
    except subprocess.TimeoutExpired: code = 124
    text = log.read_text(encoding='utf-8', errors='replace') if log.exists() else ''
    return code, [l for l in text.splitlines() if l.strip() and not l.startswith(('Godot Engine', 'OpenGL API', 'Vulkan', 'ALSA'))]

def main():
    a = sys.argv[1:]
    if not a or a[0] not in ('import', 'test', 'shot'): raise SystemExit(__doc__)
    with Lock():
        code, out = run(['--headless', '--import'], 600)
        bad = [l for l in out if 'SCRIPT ERROR' in l or 'Parse Error' in l or 'Failed to load script' in l]
        if a[0] == 'import' or bad:
            print('\n'.join(out[-60:] if bad else out[-5:])); print('ОШИБКИ В СКРИПТАХ' if bad else 'OK'); raise SystemExit(1 if bad else 0)
        if a[0] == 'test': code, out = run(['--headless', '-s', 'res://tools/run_tests.gd', '--', *a[1:]], 300)
        else: code, out = run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/shot.gd', '--', *a[1:]], 300)
    print('\n'.join(out[-80:]))
    if a[0] == 'test' and not code and any('SCRIPT ERROR' in l for l in out):
        code = 1; print('ПЛОХО: тесты прошли, но в выводе есть SCRIPT ERROR (выше)')
    print('код', code, '(124: зависло)' if code == 124 else ''); raise SystemExit(code)

if __name__ == '__main__': main()
