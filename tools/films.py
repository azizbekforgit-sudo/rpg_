"""Готовые ролики в игру: inbox/story/<миссия>/film_start.mp4 (или film.mp4) и film_end.mp4 -> assets/story/<миссия>_start.ogv и _end.ogv.
python tools/films.py            все миссии
python tools/films.py birthday   одна
Данные править не нужно: сценка с полем film сама покажет ролик, если файл есть. Нет файла: останется сценка.
Глава 1 собрана из одного ролика chapter_one.ogv, её этот скрипт не трогает."""
import json, pathlib, subprocess, sys
sys.stdout.reconfigure(encoding='utf-8')
LIMIT = 95e6 # байт: больше GitHub не берёт
SIZE = 'scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:-1:-1'


def convert(src, dst):
    import imageio_ffmpeg
    tmp = dst.with_suffix('.part.ogv')
    for q in (7, 5, 3, 1):
        subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), '-v', 'error', '-y', '-i', str(src), '-vf', SIZE, '-c:v', 'libtheora', '-q:v', str(q),
            '-g', '30', '-c:a', 'libvorbis', '-q:a', '5', str(tmp)], check=True)
        if tmp.stat().st_size < LIMIT: break
    tmp.replace(dst)


missions = sys.argv[1:] or [p.stem for p in sorted(pathlib.Path('assets/data/missions').glob('*.json'))]
for name in missions:
    data = json.loads(pathlib.Path(f'assets/data/missions/{name}.json').read_text(encoding='utf-8'))
    for part in [s['film'] for s in data['stages'] if 'film' in s]:
        names = ['film_start.mp4', 'film.mp4'] if part == 'start' else [f'film_{part}.mp4']
        src = next((p for n in names if (p := pathlib.Path('inbox/story') / name / n).exists()), None)
        dst = pathlib.Path(f'assets/story/{name}_{part}.ogv')
        if src is None: print('нет ролика:', name, part)
        elif dst.exists() and dst.stat().st_mtime >= src.stat().st_mtime: print('уже готов:', dst)
        else: convert(src, dst); print('готово:', dst, round(dst.stat().st_size / 1e6, 1), 'МБ')
