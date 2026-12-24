"""Собрать город заново: карта, новые районы и правки команды 4 из docs/plan6/life. 3-6 минут. Можно повторять сколько угодно раз.
  python tools/port/build_city.py
Исходные данные лежат в .agents/team4/base (копия до первого запуска), исходная карта в tools/port/source. Игру не запускает."""
import json, os, pathlib, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
HERE = pathlib.Path(__file__).resolve().parent; ROOT = HERE.parents[1]; DATA = ROOT / 'assets/data'; BASE = ROOT / '.agents/team4/base'; SRC = HERE / 'source'
FILES = ('road_graph', 'foot_graph', 'npc_poi', 'prop_index', 'places', 'objects')
sys.path.insert(0, str(HERE))


def source():
    """карта старой игры: склеить из частей"""
    f = SRC / 'game_fix.rbxl'; size = 53903773
    if not f.exists() or f.stat().st_size != size:
        parts = sorted(SRC.glob('game_fix.part*')); tmp = SRC / 'game_fix.tmp'
        with open(tmp, 'wb') as o:
            for p in parts: o.write(p.read_bytes())
        if tmp.stat().st_size != size: raise SystemExit(f'СТОП: карта склеилась не целиком, частей {len(parts)}')
        os.replace(tmp, f)
    return f


def run(name, *args):
    t = time.time(); print('  ' + name, flush=True)
    r = subprocess.run([sys.executable, HERE / name, *args], cwd=ROOT, env={**os.environ, 'PYTHONIOENCODING': 'utf-8'}, capture_output=True, text=True, encoding='utf-8', errors='replace')
    if r.returncode: print((r.stdout + r.stderr)[-3000:]); raise SystemExit(f'СТОП: {name} не сработал')
    print(f'    {time.time() - t:.0f} с'); return r.stdout


def main():
    import city_life, city_new
    t = time.time(); src = source()
    if not (BASE / 'DONE').exists():
        BASE.mkdir(parents=True, exist_ok=True)
        for n in FILES: shutil.copyfile(DATA / f'{n}.json', BASE / f'{n}.json')
        (BASE / 'DONE').touch()
    for f in sorted(city_new.LIFE.glob('zone_*.json')):                # сломанный файл зоны не портит остальное
        try: bad = city_life.problems(json.load(open(f, encoding='utf-8')), f.name)
        except ValueError as e: bad = [f'{f.name} не читается: {e}']
        if bad: raise SystemExit('СТОП, исправь и запусти ещё раз:\n' + '\n'.join(bad))
    for n in FILES: shutil.copyfile(BASE / f'{n}.json', DATA / f'{n}.json')
    city_life.places()
    out = run('export_map.py', src, ROOT); print(next((l for l in out.splitlines() if l.startswith('Новые места')), ''))
    city_new.clean(); city_life.merge()
    for n in ('cover.py', 'details.py'): run(n)
    print(f'ГОРОД СОБРАН за {time.time() - t:.0f} с')


if __name__ == '__main__': main()
