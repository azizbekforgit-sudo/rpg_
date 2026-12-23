#!/usr/bin/env python3
"""Чистые данные Luau (файл вида `return { ... }`) в JSON. Код и функции не выполняет.
  python tools/port/lua2json.py <файл.luau> <файл.json>
Таблица-список → массив, таблица с ключами → объект. Смешанная: объект, номера ключей строками с "1"."""
import json, re, sys
TOK = re.compile(r'''\s+|::\s*[A-Za-z_][\w.]*\??|--\[\[.*?\]\]|--[^\n]*|(?P<s>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|(?P<n>-?(?:0x[0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?))|(?P<w>[A-Za-z_][\w.]*)|(?P<p>[{}\[\]=,;()])''', re.S)

def tokens(t):
    o = 0
    while o < len(t):
        m = TOK.match(t, o)
        if not m: raise SystemExit(f'не понял строку {t.count(chr(10), 0, o) + 1}: {t[o:o + 60]!r}')
        o = m.end()
        if m.lastgroup: yield m.lastgroup, m.group(m.lastgroup)
    yield 'end', ''

def unq(s):
    s = s[1:-1]
    return re.sub(r'\\(\d{1,3}|.)', lambda m: chr(int(m[1])) if m[1].isdigit() else {'n': '\n', 't': '\t'}.get(m[1], m[1]), s)

def parse(text):
    i = text.find('\nreturn') + 1 if not text.lstrip().startswith('return') else text.find('return')
    T = list(tokens(text[i + 6:])); k = 0
    def value():
        nonlocal k
        a, v = T[k]; k += 1
        if a == 's': return unq(v)
        if a == 'n': return int(v, 16) if 'x' in v else (float(v) if re.search(r'[.eE]', v) else int(v))
        if a == 'w':
            if v in ('true', 'false', 'nil'): return {'true': True, 'false': False, 'nil': None}[v]
            if T[k][1] == '(':      # Vector3.new(1, 2, 3), Color3.fromRGB(...) → ["Vector3.new", 1, 2, 3]
                k += 1; out = [v]
                while T[k][1] != ')':
                    out.append(value())
                    if T[k][1] == ',': k += 1
                k += 1; return out
            return v
        if v != '{': raise SystemExit(f'не данные, а код: {v!r}')
        arr, obj = [], {}
        while T[k][1] != '}':
            if T[k][1] == '[':
                k += 1; key = value(); k += 2; obj[str(key)] = value()
            elif T[k][0] == 'w' and T[k + 1][1] == '=':
                key = T[k][1]; k += 2; obj[key] = value()
            else: arr.append(value())
            if T[k][1] in (',', ';'): k += 1
        k += 1
        if obj: return {**{str(n + 1): x for n, x in enumerate(arr)}, **obj}
        return arr
    return value()

def load(path):
    with open(path, encoding='utf-8-sig') as f: return parse(f.read())
if __name__ == '__main__':
    if len(sys.argv) != 3: raise SystemExit(__doc__)
    json.dump(load(sys.argv[1]), open(sys.argv[2], 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
