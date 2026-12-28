#!/usr/bin/env python3
"""Запуск Godot для агентов. Очередь одна на всех: пока работает один, остальные ждут (память 16 ГБ).
  python tools/godot.py import                 обновить импорт и имена классов
  python tools/godot.py code                   открыть каждый .gd из scripts и tools; файл, строка, ошибка; код 1
  python tools/godot.py test [часть имени]     тесты tests/test_*.gd без окна
  python tools/godot.py doors [all]            робот без окна заходит в дома и школы: DOORS_OK или список закрытых дверей
  python tools/godot.py bot fire:drill:yard [runs=3] [crime] [memo=ключ=число]   робот-игрок проходит задачу нажатиями
  python tools/godot.py bot all|fire|fire:cat [runs=3]      много задач, итог в docs/fix/ROBOT.md; журналы в docs/fix/robot
  python tools/godot.py shot <имя> [--at x,y,z] [--look x,y,z] [--do "move_forward:3 interact:0.2 wait:1"] [--quality phone]
        настоящая игра на видеокарте, снимок docs/proof/<имя>.png. Открой его через Read и ПОСМОТРИ
Путь к Godot: переменная GODOT или .agents/godot_path.txt"""
import os, pathlib, re, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[1]; SAVED = ROOT / '.agents/godot_path.txt'; LOCK = ROOT / '.agents/godot.lock'; QUEUE = ROOT / '.godot/queue'; STAMP = ROOT / '.godot/import_clean'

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

def alive(pid):
    """жив ли процесс; не знаем: считаем живым"""
    if os.name != 'nt':
        try: os.kill(pid, 0); return True
        except ProcessLookupError: return False
        except OSError: return True
    import ctypes
    k = ctypes.windll.kernel32; h = k.OpenProcess(0x1000, False, pid)
    if not h: return k.GetLastError() == 5  # 5: есть, но чужой
    n = ctypes.c_ulong(); k.GetExitCodeProcess(h, ctypes.byref(n)); k.CloseHandle(h); return n.value == 259

class Lock:
    """один Godot на всех, по очереди: кто раньше пришёл, тот раньше запустит. Замок мёртвого процесса снимается сразу"""
    def __enter__(self):
        QUEUE.mkdir(parents=True, exist_ok=True)
        self.me = QUEUE / f'{time.time_ns()}_{os.getpid()}'; self.me.touch(); end = time.time() + 1800
        try:
            while time.time() < end:
                if self.first():
                    try:
                        f = os.open(LOCK, os.O_CREAT | os.O_EXCL | os.O_WRONLY); os.write(f, str(os.getpid()).encode()); os.close(f); return
                    except (FileExistsError, PermissionError): self.stale()
                time.sleep(1)
        finally: self.me.unlink(missing_ok=True)
        raise SystemExit('Godot занят 30 минут, повтори')
    def first(self):
        for t in sorted(QUEUE.iterdir(), key=lambda t: int(t.name.split('_')[0])):
            if t == self.me: return True
            if alive(int(t.name.split('_')[1])): return False
            t.unlink(missing_ok=True)
        return True
    def stale(self):
        try:
            pid = LOCK.read_text().strip()
            if pid and not alive(int(pid)) or time.time() - LOCK.stat().st_mtime > 1600: LOCK.unlink()
        except (OSError, ValueError): pass
    def __exit__(self, *_):
        try: LOCK.unlink()
        except OSError: pass

def update():
    """импорт, только если файлы менялись с прошлого чистого импорта. Отдаёт код и вывод"""
    was = STAMP.stat().st_mtime if STAMP.exists() else 0; now = time.time()
    if not any(f.stat().st_mtime > was for d in ('scripts', 'tools', 'tests', 'assets', 'scenes') for f in (ROOT / d).rglob('*') if f.is_file()): return 0, []
    code, out = run(['--headless', '--import'], 600)
    if not code and not any('SCRIPT ERROR' in l or 'Parse Error' in l or 'Failed to load script' in l for l in out): STAMP.touch(); os.utime(STAMP, (now, now))
    return code, out

def run(args, limit, env=None, log=None):
    log = log or ROOT / '.agents/godot.log'
    try: code = subprocess.run([exe(), '--path', str(ROOT), '--log-file', str(log), *args], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=limit, env=env).returncode
    except subprocess.TimeoutExpired: code = 124
    text = log.read_text(encoding='utf-8', errors='replace') if log.exists() else ''
    return code, [l for l in text.splitlines() if l.strip() and not l.startswith(('Godot Engine', 'OpenGL API', 'Vulkan', 'ALSA'))]

def errors(lines):
    """строки лога -> 'файл:строка: ошибка' без повторов"""
    found = []
    for i, l in enumerate(lines):
        if not l.startswith('SCRIPT ERROR:'): continue
        at = re.search(r'\((res://[^)]*?):(\d+)\)', lines[i + 1] if i + 1 < len(lines) else '')
        where = f'{at[1][6:]}:{at[2]}' if at else '?'
        item = f'{where}: {l[len("SCRIPT ERROR:"):].strip()}'
        if item not in found: found.append(item)
    for l in lines:  # файл не открылся, а строки с ошибкой нет
        m = re.match(r'(?:CHECK_BAD |ERROR: Failed to load script ")res://([^"]+\.gd)', l)
        if m and not any(x.startswith(m[1] + ':') for x in found): found.append(f'{m[1]}:?: не открылся')
    return found

def code_check():
    with Lock():
        update()
        code, out = run(['--headless', '-s', 'res://tools/check_code.gd'], 300)
    bad = errors(out)
    done = next((l.split()[1] for l in out if l.startswith('CHECK_DONE ')), None)
    print('\n'.join(bad))
    if done is None: print('\n'.join(out[-20:])); print('Проверка не дошла до конца, код', code)
    print(f'ОШИБОК: {len(bad)}' if bad else f'OK, проверено файлов: {done}')
    raise SystemExit(1 if bad or done is None else 0)

def bot(a):
    """робот-игрок: каждый прогон отдельный запуск со своей папкой данных, сохранение игрока не трогает"""
    import json
    if not a: raise SystemExit(__doc__)
    runs = int(next((x[5:] for x in a if x.startswith('runs=')), 3)); extra = [x for x in a[1:] if not x.startswith('runs=')]
    todo = []
    for job in ('fire', 'build', 'police'):
        for t in json.loads((ROOT / f'assets/data/work/{job}.json').read_text(encoding='utf-8'))['tasks']:
            todo += [f"{job}:{t['id']}:{v['id']}" for v in t['variants']]
    todo = [x for x in todo if a[0] == 'all' or x == a[0] or x.startswith(a[0] + ':')]
    if not todo: raise SystemExit('Нет такой задачи: ' + a[0])
    home = ROOT / '.godot/bot_user'; home.mkdir(parents=True, exist_ok=True)
    env = {**os.environ, 'APPDATA': str(home)}
    book = ROOT / '.agents/bot_results.json'
    failed = 0
    for one in todo:
        good, why = 0, []
        for n in range(1, runs + 1):
            with Lock():  # между прогонами Godot свободен для остальных
                update()
                code, out = run(['--headless', '--fixed-fps', '60', '-s', 'res://tools/play_bot.gd', '--', one, f'run={n}', f'seed={n}', *extra], 330, env)
            said = next((l for l in out if l.startswith(('BOT_OK', 'BOT_BAD'))), f'BOT_BAD робот не дошёл до конца, код {code}')
            errs = errors(out)
            print(one, f'прогон {n}:', said, *(f'\n   {e}' for e in errs[:5]), flush=True)
            if said == 'BOT_OK': good += 1
            else: why.append(said[8:])
        failed += good < runs
        if not extra:  # особые прогоны (crime, memo) в таблицу не идут
            all_ = json.loads(book.read_text(encoding='utf-8')) if book.exists() else {}
            all_[one] = {'good': good, 'runs': runs, 'why': why[0] if why else '', 'when': time.strftime('%d.%m %H:%M')}
            book.write_text(json.dumps(all_, ensure_ascii=False, indent=1), encoding='utf-8')
            rows = ['# Робот-игрок: кто прошёл', '', 'Собирает `python tools/godot.py bot`. Журналы: `docs/fix/robot/<задача>_<вариант>.txt`.', '',
                    '| Задача | Вариант | Прошёл | Когда | Где упал |', '| --- | --- | --- | --- | --- |']
            rows += [f"| {k.rsplit(':', 1)[0]} | {k.rsplit(':', 1)[1]} | {v['good']} из {v['runs']} | {v['when']} | {v['why'].replace('|', '/')} |" for k, v in all_.items()]
            (ROOT / 'docs/fix/ROBOT.md').write_text('\n'.join(rows) + '\n', encoding='utf-8')
    print(f'ИТОГО задач {len(todo)}, прошли все прогоны {len(todo) - failed}')
    raise SystemExit(1 if failed else 0)

def main():
    a = sys.argv[1:]
    if a[:1] == ['bot']: bot(a[1:])
    if a[:1] == ['code']: code_check()
    if not a or a[0] not in ('import', 'test', 'shot', 'doors'): raise SystemExit(__doc__)
    with Lock():
        code, out = run(['--headless', '--import'], 600) if a[0] == 'import' else update()
        bad = [l for l in out if 'SCRIPT ERROR' in l or 'Parse Error' in l or 'Failed to load script' in l]
        if a[0] == 'import' or bad:
            print('\n'.join(out[-60:] if bad else out[-5:])); print('ОШИБКИ В СКРИПТАХ' if bad else 'OK'); raise SystemExit(1 if bad else 0)
        if a[0] == 'test': code, out = run(['--headless', '-s', 'res://tools/run_tests.gd', '--', *a[1:]], 300)
        elif a[0] == 'doors':
            code, out = run(['--headless', '-s', 'res://tools/check_doors.gd', '--', *a[1:]], 7200 if 'all' in a else 1500)
            out = [l for l in out if l.strip().startswith(('дверь', 'НЕ ВОШ', 'ДВЕРИ', 'DOORS', 'SCRIPT ERROR'))]
            code = code or int(not any(l == 'DOORS_OK' for l in out))
        else: code, out = run(['--windowed', '--resolution', '1280x720', '-s', 'res://tools/shot.gd', '--', *a[1:]], 300)
    print('\n'.join(out[-80:]))
    if a[0] == 'test' and not code and any('SCRIPT ERROR' in l for l in out):
        code = 1; print('ПЛОХО: тесты прошли, но в выводе есть SCRIPT ERROR (выше)')
    print('код', code, '(124: зависло)' if code == 124 else ''); raise SystemExit(code)

if __name__ == '__main__': main()
