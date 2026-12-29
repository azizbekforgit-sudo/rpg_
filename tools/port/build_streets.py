#!/usr/bin/env python3
"""Улицы, деревья и дома одной командой. Запускать после build_city.py и districts.py. 10-15 минут, игру не открывает.
  python tools/port/build_streets.py            собрать (можно повторять: каждый раз начинает с чистой карты)
  python tools/port/build_streets.py --fresh    карту или районы собрали заново: запомнить новую чистую карту
  python tools/port/build_streets.py --undo     вернуть карту, какой была до улиц
Нужно: pip install numpy scipy shapely opencv-python pillow"""
import os,pathlib,shutil,subprocess,sys,time
for s in(sys.stdout,sys.stderr):s.reconfigure(encoding='utf-8',errors='replace')
HERE=pathlib.Path(__file__).resolve().parent;ROOT=HERE.parents[1];BASE=ROOT/'.agents/streets_base'
LOCK=ROOT/'assets/BUILDING'      # пока файл есть, игра не запускается (scripts/core/map_lock.gd): карта наполовину готова, дома без дверей
def copy(a,b):shutil.rmtree(b,ignore_errors=True);shutil.copytree(a,b)
def main():
    LOCK.write_text('карта собирается',encoding='utf-8')
    if '--fresh' in sys.argv:shutil.rmtree(BASE,ignore_errors=True)
    if not(BASE/'DONE').exists():
        if '--undo' in sys.argv:LOCK.unlink(missing_ok=True);raise SystemExit('Чистой карты ещё нет, возвращать нечего')
        for n in('map','districts'):copy(ROOT/'assets'/n,BASE/n)
        (BASE/'DONE').touch()
    else:
        for n in('map','districts'):copy(BASE/n,ROOT/'assets'/n)
    if '--undo' in sys.argv:shutil.rmtree(ROOT/'assets/streets',ignore_errors=True);shutil.rmtree(ROOT/'assets/blocks',ignore_errors=True);LOCK.unlink(missing_ok=True);print('КАРТА ВОЗВРАЩЕНА');return
    (HERE/'streets_lib/cache').mkdir(exist_ok=True);env={**os.environ,'PYTHONIOENCODING':'utf-8','PYTHONUTF8':'1'};t0=time.time()
    for n in('roads2026.py','streets_lib/load.py','streets_lib/prov.py --own','streets.py','streets_build.py','streets_clean.py','streets_foot.py','houses.py','blocks.py','own_houses.py','posts.py','streets_cover.py','streets_lib/audit.py','goals.py'):
        t=time.time();print(n,flush=True);r=subprocess.run([sys.executable,HERE/n.split()[0],*n.split()[1:]],cwd=ROOT,env=env,capture_output=True,text=True,encoding='utf-8',errors='replace')
        print('\n'.join('    '+l[:400] for l in(r.stdout.splitlines()[-4:])),f'\n    {time.time()-t:.0f} с',flush=True)
        if r.returncode:print(r.stderr[-3000:]);raise SystemExit(f'СТОП: {n}. Вернуть как было: python tools/port/build_streets.py --undo')
    LOCK.unlink(missing_ok=True)
    print(f'УЛИЦЫ СОБРАНЫ за {time.time()-t0:.0f} с')
main()
