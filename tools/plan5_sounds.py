#!/usr/bin/env python3
"""План 5: сырые mp3 из ElevenLabs -> assets/sounds. mono, без тишины, ровная громкость, петли без щелчка, проверка.
  python tools/plan5_sounds.py <папка raw с index.json>     сделать файлы и docs/plan5/sounds.json
  python tools/plan5_sounds.py --check                       проверить то, что лежит в assets/sounds"""
import json, os, pathlib, subprocess, sys, wave
from concurrent.futures import ThreadPoolExecutor
import numpy as np
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[1]; OUT = ROOT / 'assets/sounds'; LIST = ROOT / 'docs/plan5/sounds.json'
def ffmpeg():
    if os.environ.get('FFMPEG'): return os.environ['FFMPEG']
    import imageio_ffmpeg; return imageio_ffmpeg.get_ffmpeg_exe()
FF = ffmpeg(); SR = 32000; LOOP_SR = 44100

def load(p, sr):
    raw = subprocess.run([FF, '-v', 'error', '-i', str(p), '-ac', '1', '-ar', str(sr), '-f', 'f32le', '-'], capture_output=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)
def db(x): return 20 * np.log10(max(x, 1e-9))
def rms(x): return float(np.sqrt((x ** 2).mean())) if len(x) else 0.0
def env(x, sr, ms=10):
    n = max(1, int(sr * ms / 1000)); return np.sqrt(np.convolve(x ** 2, np.ones(n) / n, 'same'))

def single(x, sr, longest, one):
    """обрезать тишину; one: оставить только первое касание"""
    e = env(x, sr); top = e.max()
    on = np.nonzero(e > top * 0.06)[0]; a = max(0, on[0] - int(0.004 * sr)); b = on[-1]
    if one: # второй удар после спада не нужен
        peak = a + int(e[a:a + int(0.25 * sr)].argmax()); low = np.nonzero(e[peak:] < top * 0.12)[0]
        if len(low): b = min(b, peak + low[0] + int(0.05 * sr))
    b = min(b + int(0.03 * sr), len(x), a + int(longest * sr)); x = x[a:b].copy()
    i = min(len(x) // 4, int(0.002 * sr)); o = min(len(x) // 2, int(0.03 * sr))
    x[:i] *= np.linspace(0, 1, i); x[-o:] *= np.linspace(1, 0, o) ** 2
    return x
def level(x, sr, want):
    """громкость по самым громким 200 мс, пик не выше -1 дБ"""
    n = min(len(x), int(0.2 * sr)); loud = np.sqrt(np.convolve(x ** 2, np.ones(n) / n, 'valid').max())
    x = x * 10 ** (want / 20) / max(loud, 1e-6); p = np.abs(x).max()
    return x * min(1.0, 0.89 / p)
def looped(x, sr, steady):
    x = x - x.mean()
    if steady: # мотор и шины: убрать плавание громкости
        n = int(0.4 * sr); pad = np.pad(x, n, 'reflect'); e = env(pad, sr, 400)[n:-n]; x = x * np.clip(np.median(e) / np.maximum(e, 1e-6), 0.4, 2.5)
    f = int(0.3 * sr); k = np.linspace(0, np.pi / 2, f); y = x[:-f].copy()
    y[:f] = x[:f] * np.sin(k) + x[-f:] * np.cos(k)
    return y
def save_wav(p, x, sr):
    with wave.open(str(p), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())
def save_ogg(p, x, sr):
    subprocess.run([FF, '-v', 'error', '-y', '-f', 'f32le', '-ar', str(sr), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '4', str(p)], input=x.astype('<f4').tobytes(), check=True)
def seam(x):
    """скачок на стыке петли против обычного шага сигнала (больше 1 = слышно)"""
    return abs(x[0] - x[-1]) / (np.percentile(np.abs(np.diff(x)), 99.5) + 1e-9)

def check(p):
    loop = p.suffix == '.ogg'; x = load(p, LOOP_SR if loop else SR); sr = LOOP_SR if loop else SR
    if not len(x): return dict(name=p.stem, bad=['пустой'])
    r = dict(name=p.stem, sec=round(len(x) / sr, 2), rms=round(db(rms(x)), 1), peak=round(db(np.abs(x).max()), 1), loop=loop, kb=round(p.stat().st_size / 1024), bad=[])
    if r['peak'] > -0.1: r['bad'].append('перегруз')
    if r['rms'] < -45: r['bad'].append('тихий')
    if loop:
        r['seam'] = round(seam(x), 2)
        if r['seam'] > 1.5: r['bad'].append('щелчок на стыке')
        if (env(x, sr, 200) < rms(x) * 0.03).mean() > 0.3: r['bad'].append('много тишины')
    else:
        if abs(x[0]) > 0.03 or abs(x[-1]) > 0.03: r['bad'].append('щелчок на краю')
        if len(x) / sr < 0.03: r['bad'].append('слишком короткий')
    return r

def make(job):
    name, src, loop, want, longest, one, steady = job
    sr = LOOP_SR if loop else SR; x = load(src, sr)
    if loop: x = level(looped(x, sr, steady), sr, want); p = OUT / f'{name}.ogg'; save_ogg(p, x, sr)
    else: x = level(single(x, sr, longest, one), sr, want); p = OUT / f'{name}.wav'; save_wav(p, x, sr)
    return check(p)

def report(rows):
    bad = [r for r in rows if r['bad']]
    print('файлов', len(rows), 'плохих', len(bad), 'всего МБ', round(sum(r.get('kb', 0) for r in rows) / 1024, 1))
    for r in bad: print('  ', r)

def main():
    if sys.argv[1:] == ['--check']:
        with ThreadPoolExecutor(8) as t: report(list(t.map(check, sorted([*OUT.glob('*.wav'), *OUT.glob('*.ogg')])))); return
    raw = pathlib.Path(sys.argv[1]); index = json.loads((raw / 'index.json').read_text(encoding='utf-8'))
    items = json.loads(LIST.read_text(encoding='utf-8')); by = {v['prompt']: k for k, v in index.items() if 'sound' in v['model']}
    jobs = []
    for it in items:
        k = by.get(it['prompt'])
        if k: it['id'] = k; jobs.append((it['name'], raw / f'{k}.mp3', it['loop'], it['db'], it.get('max', 3.0), it.get('one', False), it.get('steady', False)))
    with ThreadPoolExecutor(8) as t: rows = list(t.map(make, jobs))
    got = {r['name']: r for r in rows}
    for it in items:
        if it['name'] in got: it['sec'] = got[it['name']].get('sec')
    LIST.write_text(json.dumps(items, ensure_ascii=False, indent=0), encoding='utf-8')
    report(rows); print('нет исходника:', [it['name'] for it in items if 'id' not in it])
if __name__ == '__main__': main()
