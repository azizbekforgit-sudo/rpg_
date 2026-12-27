#!/usr/bin/env python3
"""План 11: тексты длинных записей по голосам и нарезка их по времени слов.
  python tools/plan11_voices.py prep <папка> [повод ...] [--list файл.json]   prompts.json: {запись: {voice, voice_id, prompt, names}}
  python tools/plan11_voices.py cut <папка>      рядом с prompts.json лежат <запись>.mp3 и <запись>.words.json (или .asr.json от faster-whisper)
  python tools/plan11_voices.py asr <папка>      времена слов для нарезки (faster-whisper, бесплатно)
  python tools/plan11_voices.py check            проверить все фразы, список подозрительных в docs/plan11/VOICE_CHECK.md
  python tools/plan11_voices.py horns            длинные гудки из коротких
Списки: assets/data/npc_talk.json -> assets/sounds/npc2/<голос>_<повод>_<n>.ogg;
--list: {"имя": ["голос", "текст"]} -> assets/sounds/<имя>.ogg (имя может быть radio/host_1)."""
import difflib, json, pathlib, re, subprocess, sys
import numpy as np
from plan5_sounds import FF, ROOT, load, db, rms, env, save_wav
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
SR = 44100; LOUD = -19.0; MOST = 2500; PAUSE = '\n\n'
VOICES = {'player': 'bDJQcOh7Vzvk2j8eRgfy', 'm1': 'Ylbe36Z5KbFjBDEAnXRR', 'm2': 'YY4lM0ZOtdbkftmYYnIQ', 'm3': 'xrpEtydi1ZmspNmYkdHD',
    'm4': 'mTxt5JXLmTu461tUrTvK', 'm5': 'XgJs7slXcMkNQcxMiDK0', 'f1': 'dQR1p9Ft6NUixxE7xn1l', 'f2': 'be8NaFhayAGetAu9Itv2',
    'f3': 'NZLetqzwvc4sw8rh7yyH', 'host': 'mY0YxMXv0dEmGmwyZBCe'}
ORDER = 'crash_shout crash_end honk_wait small_talk cut_off red_run phone_talk hello_taxi weather see_crash see_fight see_pole'.split()

def lines(extra=None):
    """[(файл от assets/sounds без .ogg, голос, текст)] в порядке записи"""
    if extra: return [(k, v[0], v[1]) for k, v in json.loads(pathlib.Path(extra).read_text(encoding='utf-8')).items()]
    d = json.loads((ROOT / 'assets/data/npc_talk.json').read_text(encoding='utf-8'))
    out = []
    for why in sorted(d, key=lambda w: ORDER.index(w) if w in ORDER else 99):
        for voice, list_ in d[why].items(): out += [(f'npc2/{voice}_{why}_{n}', voice, q[0]) for n, q in enumerate(list_, 1)]
    return out

def prep(folder, reasons, extra):
    folder.mkdir(parents=True, exist_ok=True); old = folder / 'prompts.json'
    out = json.loads(old.read_text(encoding='utf-8')) if old.exists() else {}
    taken = {n for q in out.values() for n in q['names']}
    todo = [l for l in lines(extra) if l[0] not in taken and not (ROOT / f'assets/sounds/{l[0]}.ogg').exists()
        and (not reasons or any(f'_{r}_' in l[0] for r in reasons))]
    for voice in dict.fromkeys(l[1] for l in todo):
        part = []
        def flush():
            if not part: return
            key = f'{voice}_{sum(q["voice"] == voice for q in out.values()) + 1}'
            out[key] = dict(voice=voice, voice_id=VOICES[voice], prompt=PAUSE.join(t for _, t in part), names={n: t for n, t in part})
            part.clear()
        for name, v, text in todo:
            if v != voice: continue
            if part and len(PAUSE.join(t for _, t in part) + PAUSE + text) > MOST: flush()
            part.append((name, text))
        flush()
    old.write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding='utf-8')
    for k, v in out.items(): print(k, len(v['names']), 'фраз', len(v['prompt']), 'знаков')

# распознавание иногда пишет узбекскую речь кириллицей: переводим, чтобы совпало с латиницей
CYR = str.maketrans(dict(zip('абвгдежзийклмнопрстуфхцчшщыэюяқғҳўіәөүңё', 'a b v g d e j z i y k l m n o p r s t u f x s ch sh sh i e yu ya q g h o i a o u n yo'.split())))
def norm(t): return re.sub(r'[^a-zа-я0-9]', '', re.sub(r'\[[^\]]*\]', '', t).lower().translate(CYR))

def bounds(words, texts):
    """words: [{text,start,end}] из записи; texts: фразы по порядку -> [(начало, конец)] каждой в секундах.
    Распознавание ошибается в буквах, поэтому границы ищем по общему тексту, а не по счёту слов."""
    spoken = []; tag = False
    for w in words: # пометки "[long pause]" приходят по словам
        tag = tag or w['text'].startswith('[')
        if not tag and norm(w['text']): spoken.append(w)
        if w['text'].endswith(']'): tag = False
    words = spoken
    heard = ''.join(norm(w['text']) for w in words); want = ''.join(map(norm, texts))
    at = np.cumsum([0] + [len(norm(w['text'])) for w in words]) # где в heard начинается каждое слово
    blocks = difflib.SequenceMatcher(None, want, heard, autojunk=False).get_matching_blocks()
    xs, ys = [0], [0]
    for b in blocks:
        if b.size: xs += [b.a, b.a + b.size]; ys += [b.b, b.b + b.size]
    xs.append(len(want)); ys.append(len(heard))
    cuts = [0]; pos = 0
    for t in texts[:-1]:
        pos += len(norm(t)); near = int(np.argmin(np.abs(at - np.interp(pos, xs, ys))))
        cuts.append(max(near, cuts[-1] + 1))
    cuts.append(len(words))
    return [(words[a]['start'], words[b - 1]['end']) for a, b in zip(cuts, cuts[1:])]

def pauses(x):
    """тихие участки записи: [(начало, конец)] в секундах"""
    e = env(x, SR)[::SR // 100]; low = e < e.max() * 0.03; out = []; i = 0
    while i < len(e):
        j = i
        while j < len(e) and low[j] == low[i]: j += 1
        if low[i] and j - i >= 6: out.append((i / 100, j / 100))
        i = j
    return out

def cuts(x, spans):
    """границы фраз: самая длинная пауза рядом с местом, которое дало распознавание (оно спешит на 0,1-0,3 с)"""
    gaps = pauses(x); e = env(x, SR)[::SR // 100]; edge = [0.0]
    for a, b in zip(spans, spans[1:]):
        mid = (a[1] + b[0]) / 2
        near = [g for g in gaps if g[1] > mid - .25 and g[0] < mid + .55 and (g[0] + g[1]) / 2 > edge[-1] + .5] # одну паузу два раза не берём
        if near:
            g = max(near, key=lambda g: (g[1] - g[0]) - .3 * abs((g[0] + g[1]) / 2 - mid - .15)); edge.append((g[0] + g[1]) / 2)
        else:
            i = int(max(mid - .2, edge[-1] + .5) * 100); j = max(int((mid + .4) * 100), i + 1); edge.append((i + int(np.argmin(e[i:j]))) / 100)
    edge.append(len(x) / SR)
    return list(zip(edge, edge[1:]))

def write(x, a, b, name):
    y = x[int(a * SR):int(b * SR)]; e = env(y, SR); on = np.nonzero(e > e.max() * 0.03)[0]
    y = y[max(0, on[0] - int(.02 * SR)):on[-1] + int(.06 * SR)].copy()
    y *= 10 ** (LOUD / 20) / rms(y); y = np.tanh(y * 1.1) / 1.1 * 0.95
    n = int(.008 * SR); y[:n] *= np.linspace(0, 1, n); y[-n:] *= np.linspace(1, 0, n)
    path = ROOT / f'assets/sounds/{name}.ogg'; path.parent.mkdir(parents=True, exist_ok=True)
    loud = ['-af', 'loudnorm=I=-16:TP=-1.5', '-ar', str(SR)] if name.startswith('radio/') else []
    subprocess.run([FF, '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', *loud, '-c:a', 'libvorbis', '-q:a', '3', str(path)],
        input=y.astype('<f4').tobytes(), check=True)

def cut(folder):
    for key, v in json.loads((folder / 'prompts.json').read_text(encoding='utf-8')).items():
        mp3 = folder / f'{key}.mp3'; words = folder / f'{key}.words.json'
        if not mp3.exists(): continue
        x = load(mp3, SR); names = list(v['names']); texts = list(v['names'].values())
        if not words.exists(): words = folder / f'{key}.asr.json' # своё распознавание (faster-whisper)
        w = json.loads(words.read_text(encoding='utf-8')); spans = cuts(x, bounds(w.get('words', w) if isinstance(w, dict) else w, texts))
        fix = folder / f'{key}.cuts.json' # ручная правка границ: {"номер границы": секунда}
        if fix.exists():
            edge = [s[0] for s in spans] + [spans[-1][1]]
            for i, t in json.loads(fix.read_text(encoding='utf-8')).items(): edge[int(i)] = t
            spans = list(zip(edge, edge[1:]))
        for name, (a, b) in zip(names, spans): write(x, a, b, name)
        print(key, 'нарезано', len(names))

def asr(folder):
    """свои времена слов бесплатно: pip install faster-whisper (ставили в отдельный venv), пишет <запись>.asr.json"""
    from faster_whisper import WhisperModel
    m = WhisperModel('large-v3-turbo', device='cpu', compute_type='int8')
    for p in sorted(folder.glob('*.mp3')):
        if p.with_suffix('.words.json').exists() or p.with_suffix('.asr.json').exists(): continue
        audio = load(p, 16000).astype(np.float32)
        seg, _ = m.transcribe(audio, language='uz', word_timestamps=True, condition_on_previous_text=False)
        words = [dict(text=w.word.strip(), start=float(w.start), end=float(w.end)) for s in seg for w in s.words]
        p.with_suffix('.asr.json').write_text(json.dumps(words, ensure_ascii=False), encoding='utf-8'); print(p.name, len(words), flush=True)

def check(extra):
    bad = []; got = 0; all_ = lines(extra)
    for name, _, text in all_:
        p = ROOT / f'assets/sounds/{name}.ogg'
        if not p.exists(): continue
        got += 1; x = load(p, SR); sec = len(x) / SR; rate = len(norm(text)) / max(sec, .01)
        why = []
        if not .5 <= sec <= 6: why.append(f'длина {sec:.2f} с')
        if not 4 < rate < 22: why.append(f'{rate:.0f} букв в секунду')
        if not -24 < db(rms(x)) < -12: why.append(f'громкость {db(rms(x)):.0f} дБ')
        if why: bad.append(f'- {name}: {", ".join(why)}. {text}')
    out = [f'# Проверка голосов', '', f'Файлов {got} из {len(all_)}. Подозрительных {len(bad)}.', ''] + bad
    (ROOT / 'docs/plan11/VOICE_CHECK.md').write_text('\n'.join(out) + '\n', encoding='utf-8')
    print(out[2])

def horns():
    for kind in ('mini', 'sedan', 'truck'):
        x = load(ROOT / f'assets/sounds/horn_{kind}_1.wav', 32000); n = len(x); body = x[n // 4:n * 3 // 4]; f = len(body) // 3
        k = np.linspace(0, np.pi / 2, f); y = x[:n * 3 // 4].copy()
        while len(y) < int(1.2 * 32000):
            y[-f:] = y[-f:] * np.cos(k) + body[:f] * np.sin(k); y = np.concatenate([y, body[f:]])
        y = y[:int(1.2 * 32000)]; y[-960:] *= np.linspace(1, 0, 960)
        save_wav(ROOT / f'assets/sounds/horn_long_{kind}_1.wav', y, 32000); print('horn_long_' + kind)

def main():
    a = sys.argv[1:]; extra = None
    if '--list' in a: i = a.index('--list'); extra = a[i + 1]; del a[i:i + 2]
    if a[:1] == ['prep']: prep(pathlib.Path(a[1]), a[2:], extra)
    elif a[:1] == ['cut']: cut(pathlib.Path(a[1]))
    elif a[:1] == ['asr']: asr(pathlib.Path(a[1]))
    elif a[:1] == ['check']: check(extra)
    elif a[:1] == ['horns']: horns()
    else: raise SystemExit(__doc__)
if __name__ == '__main__': main()
