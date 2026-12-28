#!/usr/bin/env python3
"""Голоса профессий и уличных случаев. Реплики: assets/data/work/*.json и assets/data/life/cases/*.json.
  python tools/work_voices.py list          docs/work/VOICE.md: все реплики, голос, текст, есть ли запись
  python tools/work_voices.py credits       сколько кредитов осталось
  python tools/work_voices.py run [--dry]   доозвучить всё, чего ещё нет, по порядку важности; не больше 90 % остатка
Одна фраза это один запрос. Нет файла: в игре идёт подпись. Ключ ElevenLabs берёт сам скрипт (переменная ELEVENLABS_API_KEY или .env), на экран его не выводит."""
import datetime, json, math, os, pathlib, re, sys, tempfile, urllib.error, urllib.request
import life_voices as life
import plan11_voices as old
from plan5_sounds import ROOT, load
JOBS = ('build', 'police', 'fire')
API = 'https://api.elevenlabs.io/v1'
MODEL = 'eleven_v4'
PRICE = 0.6   # кредитов за знак с запасом: план 12 вышел 0,52
PART = 0.9    # доля остатка, которую можно тратить
SHORT = 12    # знаков: короче этого всё равно считаем столько

HEAD = '# Расход кредитов ElevenLabs\n\n| Когда | Было | Фраз | Потрачено |\n| --- | --- | --- | --- |\n'

def work_lines():
    """[(очередь, файл от assets/sounds без .ogg, голос, текст, кто)]; 0 наём, 1 задания, 2 спасибо, 3 остальное"""
    out = []
    for job in JOBS:
        f = ROOT / f'assets/data/work/{job}.json'
        if not f.exists(): continue
        b = json.loads(f.read_text(encoding='utf-8')); boss = b.get('boss', {}).get('voice', 'm3')
        for key, l in b.get('lines', {}).items():
            who = l.get('who', ''); text = l.get('uz', '').strip(); voice = l.get('voice') or (boss if who == 'boss' else '')
            if not text or not voice: continue # цели, ответы и надписи не звучат
            if voice not in old.VOICES: print(f'СТОП {job}:{key}: голоса «{voice}» нет, строка без записи'); continue
            rank = 0 if key.startswith(('hire', 'again')) else 1 if key.startswith('brief') else 2 if key.startswith(('thank', 'rahmat')) else 3
            out.append((rank, f'work/{job}_{key}', voice, text, who))
    return out

def lines():
    rest = [(4 + q, f'life/{c}_{l}', v, t, w) for q, c, l, w, v, t in life.lines()]
    return sorted(work_lines() + rest, key=lambda x: x[0])

def ogg(name): return ROOT / f'assets/sounds/{name}.ogg'
def cost(text): return math.ceil(max(SHORT, len(text)) * PRICE)

def show():
    rows = lines(); left = [r for r in rows if not ogg(r[1]).exists()]
    out = ['# Реплики профессий и уличных случаев', '', f'Всего {len(rows)}, без записи {len(left)}, цена остального около {sum(cost(r[3]) for r in left)} кредитов.',
        'Очередь: 0 наём, 1 задания, 2 спасибо, 3 остальное, 4–6 уличные случаи. Доозвучить: `озвучить.bat`.', '',
        '| Очередь | Файл | Кто | Голос | Текст | Запись |', '| --- | --- | --- | --- | --- | --- |']
    out += [f'| {q} | {n} | {w} | {v} | {t.replace("|", "/")} | {"есть" if ogg(n).exists() else "подпись"} |' for q, n, v, t, w in rows]
    (ROOT / 'docs/work/VOICE.md').write_text('\n'.join(out) + '\n', encoding='utf-8'); print(out[2])

def key():
    k = os.environ.get('ELEVENLABS_API_KEY', '')
    env = ROOT / '.env'
    if not k and env.exists():
        m = re.search(r'^\s*(?:export\s+)?\w*ELEVEN\w*\s*=\s*["\']?([^"\'\s#]+)', env.read_text(encoding='utf-8-sig', errors='replace'), re.M | re.I)
        k = m[1] if m else ''
    if not k: raise SystemExit('СТОП: нет ключа ElevenLabs. Добавь в файл .env строку ELEVENLABS_API_KEY=...')
    return k

def ask(path, k, body=None):
    r = urllib.request.Request(API + path, headers={'xi-api-key': k, 'Content-Type': 'application/json'}, data=json.dumps(body).encode() if body else None)
    try:
        with urllib.request.urlopen(r, timeout=90) as a: return a.read(), a.headers
    except urllib.error.HTTPError as e:
        text = e.read().decode('utf-8', 'replace').replace(k, '***')[:300]
        raise SystemExit(f'СТОП: ElevenLabs ответил {e.code}: {text}')
    except OSError as e: raise SystemExit(f'СТОП: нет связи с ElevenLabs: {e}')

def balance(k):
    d = json.loads(ask('/user/subscription', k)[0]); return int(d['character_limit']) - int(d['character_count'])

def run(dry):
    todo = [r for r in lines() if not ogg(r[1]).exists()]
    if not todo: print('Озвучено всё.'); return
    k = key(); have = balance(k); room = int(have * PART); spent = 0; done = []
    print(f'Осталось кредитов {have}, можно потратить {room}. Без записи {len(todo)} фраз.')
    try:
        for _, name, voice, text, _ in todo: # строго по очереди
            if spent + cost(text) > room: print('Кредиты кончились: остальное пока подписью.'); break
            if dry: spent += cost(text); done.append(name); continue
            audio, head = ask(f'/text-to-speech/{old.VOICES[voice]}?output_format=mp3_44100_128', k, {'text': text, 'model_id': MODEL})
            spent += math.ceil(float(head.get('character-cost') or cost(text)))
            with tempfile.TemporaryDirectory() as d:
                mp3 = pathlib.Path(d) / 'a.mp3'; mp3.write_bytes(audio); x = load(mp3, old.SR); old.write(x, 0, len(x) / old.SR, name)
            done.append(name); print(f'{len(done)}. {name}', flush=True)
            if len(done) % 5 == 0: spent = max(spent, have - balance(k)) # в плане 20 счётчик вырос втрое больше ценника: верим счётчику
    finally: # оборвалось посередине: расход всё равно записан
        if done and not dry: note(have, len(done), spent)
    if dry: print(f'Проба: влезет {len(done)} фраз, около {spent} кредитов. Ничего не потрачено.'); return
    print(f'Готово: {len(done)} фраз, потрачено около {spent}.')

def note(have, count, spent):
    log = ROOT / 'docs/work/CREDITS.md'
    text = log.read_text(encoding='utf-8') if log.exists() else HEAD
    log.write_text(text + f'| {datetime.datetime.now():%d.%m.%Y %H:%M} | {have} | {count} | {spent} |\n', encoding='utf-8'); show()

def main():
    a = sys.argv[1:]
    if a == ['list']: show()
    elif a == ['credits']: print('Осталось кредитов:', balance(key()))
    elif a[:1] == ['run'] and set(a[1:]) <= {'--dry'}: run('--dry' in a)
    else: raise SystemExit(__doc__)
if __name__ == '__main__': main()
