#!/usr/bin/env python3
"""План 5: длинная запись голоса -> отдельные реплики по времени слов.
  python tools/plan5_voices.py <папка raw с index.json>  (у записи есть words, voice_id)
Жители: assets/sounds/npc/<голос>[_роль]_<повод>_<n>.ogg, глава 1: assets/story/voice/chapter_one_<id>.mp3"""
import json, pathlib, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from plan5_sounds import FF, ROOT, load, db, rms, env
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
SR = 44100; LOUD = -19.0 # дБ: ровная громкость речи
NPC = {'Ylbe36Z5KbFjBDEAnXRR': 'm1', 'YY4lM0ZOtdbkftmYYnIQ': 'm2', 'xrpEtydi1ZmspNmYkdHD': 'm3', 'mTxt5JXLmTu461tUrTvK': 'm4', 'XgJs7slXcMkNQcxMiDK0': 'm5',
       'dQR1p9Ft6NUixxE7xn1l': 'f1', 'be8NaFhayAGetAu9Itv2': 'f2', 'NZLetqzwvc4sw8rh7yyH': 'f3'}
CAST = {'bDJQcOh7Vzvk2j8eRgfy': 'player', 'AEQaBDmO9Yc9cZZjYgvW': 'aziz', 'SH7UDtqTNoER2PkENSQ6': 'soya', 'b63rH61Ny1LpEnqZDAql': 'radio'}
CHAPTER = 'Start_1 Start_2 Start_3 Ram_1 Clear_1 Clear_2 Chase_1 Chase_2 Half_1 Fight_1 Police_1 Free_1'.split()

def lines(words):
    """[текст, начало, конец]: реплики стоят подряд, их слова известны заранее"""
    return [w for w in words if not w['text'].startswith('[')]
def split(words, table):
    """table: текст -> имена файлов. Возвращает [(имена, i, j)] по порядку слов"""
    out, i = [], 0; keys = {tuple(t.split()): n for t, n in table.items()}
    while i < len(words):
        for k in sorted(keys, key=len, reverse=True):
            if tuple(w['text'] for w in words[i:i + len(k)]) == k: out.append((keys[k], i, i + len(k) - 1)); i += len(k); break
        else: raise SystemExit(f"не нашёл реплику со слова {i}: {[w['text'] for w in words[i:i + 6]]}")
    return out
def quiet(e, a, b):
    """самое тихое место между a и b секунд"""
    i, j = int(a * 100), max(int(b * 100), int(a * 100) + 1); return (i + int(np.argmin(e[i:j]))) / 100
def cut(args):
    x, a, b, path, radio = args; y = x[int(a * SR):int(b * SR)]; e = env(y, SR); on = np.nonzero(e > e.max() * 0.03)[0]
    y = y[max(0, on[0] - int(.02 * SR)):on[-1] + int(.06 * SR)].copy()
    if radio: # рация: узкая полоса, лёгкий перегруз
        f = np.fft.rfftfreq(len(y), 1 / SR); y = np.fft.irfft(np.fft.rfft(y) * ((f > 400) & (f < 3000)), len(y)); y = np.tanh(y / np.abs(y).max() * 3)
    y *= 10 ** (LOUD / 20) / rms(y); y = np.tanh(y * 1.1) / 1.1 * 0.95; n = int(.008 * SR); y[:n] *= np.linspace(0, 1, n); y[-n:] *= np.linspace(1, 0, n)
    path.parent.mkdir(parents=True, exist_ok=True); codec = ['-c:a', 'libvorbis', '-q:a', '3'] if path.suffix == '.ogg' else ['-c:a', 'libmp3lame', '-b:a', '96k']
    subprocess.run([FF, '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', *codec, str(path)], input=y.astype('<f4').tobytes(), check=True)
    return path.stem, len(y) / SR, db(rms(y)), db(np.abs(y).max()), path.stat().st_size

def main():
    raw = pathlib.Path(sys.argv[1]); index = json.loads((raw / 'index.json').read_text(encoding='utf-8'))
    d = json.loads((ROOT / 'assets/data/npc_lines.json').read_text(encoding='utf-8')); ch = json.loads((ROOT / 'assets/data/chapter_one.json').read_text(encoding='utf-8'))['lines']
    npc = {}
    for why, v in d['common'].items():
        for n, t in enumerate(v['uz'], 1): npc[t] = f'{why}_{n}'
    for role, q in d['byRole'].items():
        for why, v in q.items():
            for n, t in enumerate(v['uz'], 1): npc[t] = f'{role}_{why}_{n}'
    jobs = []; texts = {}
    for k, v in index.items():
        who = v.get('voice_id'); w = v.get('words')
        if not w or (who not in NPC and who not in CAST) or v['prompt'].startswith('Assalomu') != (who in NPC): continue
        w = lines(w); x = load(raw / f'{k}.mp3', SR); e = env(x, SR)[::SR // 100]
        found = split(w, npc if who in NPC else {ch[i]['uz']: i for i in CHAPTER if ch[i]['who'] == CAST[who]})
        # граница: самое тихое место рядом с паузой между репликами
        edge = [0.0] + [quiet(e, w[a[2]]['end'] - .12, w[b[1]]['start'] + .06) for a, b in zip(found, found[1:])] + [len(x) / SR]
        for (name, i, j), a, b in zip(found, edge, edge[1:]):
            p = ROOT / f'assets/sounds/npc/{NPC[who]}_{name}.ogg' if who in NPC else ROOT / f'assets/story/voice/chapter_one_{name}.mp3'
            jobs.append((x, a, b, p, CAST.get(who) == 'radio')); texts[p.stem] = ' '.join(q['text'] for q in w[i:j + 1])
    with ThreadPoolExecutor(8) as t: rows = list(t.map(cut, jobs))
    odd = []
    for n, sec, r, peak, size in rows:
        rate = len(texts[n]) / sec
        if not 5 < rate < 24 or sec < .3: odd.append((n, round(sec, 2), round(rate, 1), texts[n]))
    print('реплик', len(rows), 'МБ', round(sum(r[4] for r in rows) / 2**20, 2), 'пик до', round(max(r[3] for r in rows), 1), 'дБ; странная длина:', *odd, sep='\n  ')
if __name__ == '__main__': main()
