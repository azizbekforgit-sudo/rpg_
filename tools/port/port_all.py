#!/usr/bin/env python3
"""Перенос всех файлов старой игры одной командой. Старая папка только читается. Можно запускать повторно.
  python tools/port/port_all.py [путь к navoi-gta]
В конце сам ставит районы, улицы и дома (districts.py, build_streets.py --fresh, узкие места дорог): ещё 10-20 минут.
Итог и сверка: docs/port/PORT_REPORT.json. Чего не нашлось, то в списке "missing", молча ничего не пропускается."""
import json, os, pathlib, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[2]; HERE = pathlib.Path(__file__).parent
OLD = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else os.environ.get('NAVOI_OLD', r'C:\Users\ASUS\Desktop\navoi-gta'))
rep = {'missing': [], 'done': {}, 'failed': []}

def need(mod, pipname):
    try: __import__(mod)
    except ImportError: subprocess.run([sys.executable, '-m', 'pip', 'install', '--user', '-q', pipname], check=True)

def copy(src, dst, group):
    s = OLD / src
    if not s.exists(): rep['missing'].append(src); return
    d = ROOT / dst; d.parent.mkdir(parents=True, exist_ok=True)
    if not d.exists() or d.stat().st_size != s.stat().st_size: shutil.copyfile(s, d)
    rep['done'].setdefault(group, []).append(dst)

def main():
    if not (OLD / 'src').exists(): raise SystemExit(f'СТОП: нет старой игры в {OLD}')
    print('1/6 библиотеки'); [need(*x) for x in (('numpy', 'numpy'), ('lz4', 'lz4'), ('zstandard', 'zstandard'), ('imageio_ffmpeg', 'imageio-ffmpeg'),
        ('scipy', 'scipy'), ('shapely', 'shapely'), ('cv2', 'opencv-python'), ('PIL', 'pillow'))]
    env = {**os.environ, 'PYTHONIOENCODING': 'utf-8'}
    print('2/6 карта: 1,38 млн деталей', flush=True)
    place = next((OLD / 'tools/push/out' / n for n in ('game_fix.rbxl', 'game.rbxl') if (OLD / 'tools/push/out' / n).exists()), None)
    if not place: raise SystemExit('СТОП: нет tools/push/out/game_fix.rbxl')
    subprocess.run([sys.executable, HERE / 'export_map.py', place, ROOT], check=True, env=env, stdout=subprocess.DEVNULL)
    rep['map'] = json.load(open(ROOT / 'assets/map/report.json', encoding='utf-8'))
    print(f"    было {rep['map']['total']}, перенесено {rep['map']['visible']} видимых + {rep['map']['invisible']} невидимых")
    for n in ('cover', 'details'): subprocess.run([sys.executable, HERE / f'{n}.py'], check=True, env=env)   # покрытия, берега и мелочь города
    print('3/6 жители'); subprocess.run([sys.executable, HERE / 'export_people.py', OLD, ROOT], check=True, env=env)
    print('4/6 машины и звуки')
    for car in 'beach city coupe fire hill_suv monster pickup police supercar taxi tiny_car truck van'.split(): copy(f'cars/{car}/{car}_roblox.glb', f'assets/cars/{car}.glb', 'cars')
    for car in 'sedan monster truck van'.split(): copy(f'assets/vehicles/fleet/{car}_doors.glb', f'assets/cars/{car}.glb', 'cars')   # эти с открывающимися дверями
    copy('assets/vehicles/gentra/fbx/gentra_rbx.fbx', 'assets/cars/gentra.fbx', 'cars')
    for n in ('engine', 'skid', 'door'): copy(f'assets/sounds/{n}.wav', f'assets/sounds/{n}.wav', 'sounds')
    for f in sorted((OLD / 'story/voice').glob('*.mp3')): copy(f'story/voice/{f.name}', f'assets/story/voice/{f.name}', 'voice')
    print('5/6 данные')
    from lua2json import load
    jobs = [('src/shared/Story/ChapterOne.luau', 'chapter_one'), ('src/shared/FleetConfig.luau', 'fleet')]
    jobs += [(f.relative_to(OLD).as_posix(), 'rooms/' + f.stem) for f in sorted((OLD / 'src/server/Rooms/Data').glob('*.luau'))]
    (ROOT / 'assets/data/rooms').mkdir(parents=True, exist_ok=True)
    for src, name in jobs:
        try:
            json.dump(load(OLD / src), open(ROOT / f'assets/data/{name}.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':')); rep['done'].setdefault('data', []).append(name)
        except (SystemExit, Exception) as e: rep['failed'].append(f'{src}: {e}')
    for n in ('road_graph', 'foot_graph', 'npc_poi', 'prop_index', 'places', 'story_places'): copy(f'data/{n}.json', f'assets/data/{n}.json', 'data')
    f = ROOT / 'assets/data/places.json'   # площадь с ёлкой стоит перед хокимиятом (S1_GREEN, задача 9)
    places = json.load(open(f, encoding='utf-8'))
    for q in (places if isinstance(places, list) else places['places']):
        if q['id'] == 'p14': q.update(x=0.0, y=0.0, z=171.4, yaw=0)
    json.dump(places, open(f, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    import landmarks; landmarks.install(ROOT)   # новые ЦУМ, Фарход и спорт: места, точки жителей, дорожки
    ogv = ROOT / 'assets/story/chapter_one.ogv'; mp4 = OLD / 'story/video/chapter_one_preview_small.mp4'
    if not mp4.exists(): rep['missing'].append('story/video/chapter_one_preview_small.mp4')
    elif not ogv.exists():
        print('6/6 видео главы в формат Godot, несколько минут', flush=True)
        import imageio_ffmpeg
        ogv.parent.mkdir(parents=True, exist_ok=True); tmp = ogv.with_suffix('.part.ogv')
        r = subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), '-y', '-loglevel', 'error', '-i', str(mp4), '-c:v', 'libtheora', '-q:v', '7', '-g', '30', '-c:a', 'libvorbis', '-q:a', '5', str(tmp)])
        if r.returncode == 0: os.replace(tmp, ogv)
        else: rep['failed'].append('видео: ffmpeg')
    if ogv.exists(): rep['done']['video'] = ['assets/story/chapter_one.ogv']
    light = ROOT / 'assets/city'          # облегчённая карта прошлого агента, вместо неё assets/map
    if light.exists():
        to = ROOT / 'archive/city_light'; to.parent.mkdir(exist_ok=True)
        if not to.exists(): shutil.move(str(light), str(to))
    if (ROOT / 'archive').exists(): (ROOT / 'archive/.gdignore').touch()
    ig = ROOT / '.gitignore'; have = ig.read_text(encoding='utf-8') if ig.exists() else ''
    add = [x for x in ('.godot/', 'archive/', 'assets/map/', 'assets/story/*.ogv', '.agents/team1/tmp/', '__pycache__/') if x not in have]
    if add: ig.write_text(have.rstrip() + '\n' + '\n'.join(add) + '\n', encoding='utf-8')
    # районы заново: иначе --fresh запомнит за чистую карту районы, из которых прошлая сборка уже сняла старые дома
    print('районы, улицы и дома, 10-20 минут', flush=True)
    for cmd in (['districts.py'], ['build_streets.py', '--fresh'], ['district_roads.py', '--narrow']):
        subprocess.run([sys.executable, HERE / cmd[0], *cmd[1:]], check=True, env=env, cwd=ROOT)
    rep['done']['streets'] = ['assets/streets', 'assets/blocks/places.json']
    rep['time'] = time.strftime('%d.%m.%Y %H:%M'); out = ROOT / 'docs/port/PORT_REPORT.json'; out.parent.mkdir(parents=True, exist_ok=True)
    json.dump(rep, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print('ГОТОВО.', {k: len(v) for k, v in rep['done'].items()}); print('Не найдено:', rep['missing'] or 'нет'); print('Не вышло:', rep['failed'] or 'нет')

if __name__ == '__main__': main()
