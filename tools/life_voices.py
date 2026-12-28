#!/usr/bin/env python3
"""План 20: голоса случаев живого города. Реплики берёт из assets/data/life/cases/*.json.
  python tools/life_voices.py list                     docs/plan20/VOICE.md: кто, каким голосом, текст, порядок записи
  python tools/life_voices.py prep <папка> <кредитов>  prompts.json: первые по порядку фразы, на которые хватает кредитов; печатает цену
  python tools/life_voices.py cut <папка>              рядом с prompts.json лежат <запись>.mp3 и <запись>.words.json (или asr) -> assets/sounds/life
  python tools/life_voices.py asr <папка>              времена слов бесплатно (faster-whisper)
Запись: ElevenLabs, модель eleven_v4, 1 вариант, одна запись на голос. Нет файла: в игре идёт подпись."""
import json, math, pathlib, sys
import plan11_voices as old
from plan5_sounds import ROOT
CASES = ROOT / 'assets/data/life/cases'
PRICE = 0.52  # кредитов за знак: план 12, 2200 знаков стоили 1132
MOST = 1200   # больше не тратим никогда
THANKS = ('thank', 'rahmat')

def lines():
    """[(очередь, случай, строка, кто, голос, текст)]: 0 первая просьба, 1 спасибо, 2 остальное. Строки без говорящего (ответы, подсказки) не озвучиваем"""
    out = []
    for f in sorted(CASES.glob('*.json')):
        b = json.loads(f.read_text(encoding='utf-8')); cast = b.get('cast', {}); who = {}; first = None
        for i, steps in enumerate([b.get('steps', []), *b.get('branches', {}).values(), b.get('later', [])]):
            for s in steps:
                if not s.get('line') or not (s.get('do') == 'say' or i and s.get('who') or s.get('do') == 'radio_mention'): continue
                who.setdefault(s['line'], 'host' if s.get('do') == 'radio_mention' else s.get('who', ''))
                if first is None and s.get('do') == 'say' and s.get('who') != 'player': first = s['line']
        for line, name in who.items():
            text = b.get('lines', {}).get(line, {}).get('uz', '').strip()
            voice = name if name in ('player', 'host') else cast.get(name, {}).get('voice', '')
            if not text: continue
            if voice not in old.VOICES: print(f'СТОП {f.name}: у «{name}» голос «{voice}», такого нет, строка {line} без записи'); continue
            out.append((0 if line == first else 1 if line.startswith(THANKS) else 2, b['id'], line, name, voice, text))
    return sorted(out, key=lambda x: x[0]) # внутри очереди порядок файлов

def cost(texts): return math.ceil(sum(map(len, texts)) * PRICE)
def path(case, line): return ROOT / f'assets/sounds/life/{case}_{line}.ogg'

def show():
    rows = lines(); out = ['# Реплики случаев', '', f'Всего {len(rows)}, цена всех около {cost([r[5] for r in rows])} кредитов. Очередь: 0 первая просьба, 1 спасибо, 2 остальное.', '',
        '| Очередь | Случай | Строка | Кто | Голос | Текст | Запись |', '| --- | --- | --- | --- | --- | --- | --- |']
    out += [f'| {q} | {c} | {l} | {w} | {v} | {t} | {"есть" if path(c, l).exists() else "подпись"} |' for q, c, l, w, v, t in rows]
    (ROOT / 'docs/plan20/VOICE.md').write_text('\n'.join(out) + '\n', encoding='utf-8'); print(out[2])

def prep(folder, credits):
    credits = min(credits, MOST); take = []
    for q, c, l, _, v, t in lines():
        if path(c, l).exists(): continue
        extra = len(old.PAUSE) # пауза между фразами тоже знаки
        if cost([x[1] + ' ' * extra for x in take] + [t + ' ' * extra]) > credits: break # строго по очереди
        take.append((f'life/{c}_{l}', t, v))
    folder.mkdir(parents=True, exist_ok=True)
    if (folder / 'prompts.json').exists(): raise SystemExit('В папке уже есть prompts.json: возьми новую папку, чтобы не заплатить дважды')
    todo = folder / 'list.json'; todo.write_text(json.dumps({n: [v, t] for n, t, v in take}, ensure_ascii=False, indent=1), encoding='utf-8')
    old.prep(folder, [], str(todo))
    print(f'фраз {len(take)}, цена около {cost([t + "  " for _, t, _ in take])} из {credits} кредитов')

def main():
    a = sys.argv[1:]
    if a == ['list']: show()
    elif a[:1] == ['prep'] and len(a) == 3: prep(pathlib.Path(a[1]), int(a[2]))
    elif a[:1] == ['cut'] and len(a) == 2: old.cut(pathlib.Path(a[1])); show()
    elif a[:1] == ['asr'] and len(a) == 2: old.asr(pathlib.Path(a[1]))
    else: raise SystemExit(__doc__)
if __name__ == '__main__': main()
