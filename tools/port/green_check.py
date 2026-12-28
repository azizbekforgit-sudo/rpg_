#!/usr/bin/env python3
"""Сколько зелёных плит лежит на асфальте. Карту не собирает и ничего не пишет.
  python tools/port/green_check.py [папка с P.npy и own.npy вместо кэша]
Первая строка: что сняла последняя сборка (drop.npy, clean.pkl). Вторая: что останется по правилу, которое сейчас в streets.py.
Код 1, если по новому правилу зелёное остаётся."""
import json,pathlib,pickle,sys
for s in(sys.stdout,sys.stderr):s.reconfigure(encoding='utf-8',errors='replace')
import numpy as np
HERE=pathlib.Path(__file__).resolve().parent;CACHE=HERE/'streets_lib/cache';sys.path[:0]=[str(HERE),str(HERE/'streets_lib')]
from raster import City,green_report
from friend import houses
from streets import cut_flat
SRC=pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else CACHE
P=np.load(SRC/'P.npy').astype(float);own=np.load(SRC/'own.npy',allow_pickle=True);cl=json.load(open(CACHE/'cl.json'));D=pickle.load(open(CACHE/'street.pkl','rb'))
ct=City(P,cl)
def left(gone):return green_report(ct,D['road'],gone)
drop=np.load(CACHE/'drop.npy');clean=np.asarray(pickle.load(open(CACHE/'clean.pkl','rb'))['drop'])
gone=np.zeros(len(P),bool)
if max(drop.max(),clean.max())>=len(P) or SRC==CACHE and (CACHE/'P.npy').stat().st_mtime>(CACHE/'drop.npy').stat().st_mtime+600:
    print('ПОСЛЕДНЯЯ СБОРКА: P.npy новее, чем drop.npy (сборку прервали), номера деталей не совпадают, не считаю')
else:gone[drop]=True;gone[clean]=True;print('ПОСЛЕДНЯЯ СБОРКА:',left(gone)[1])
new=np.zeros(len(P),bool);cut,rest=cut_flat(ct,houses(own,P),D['street'],new);new[cut]=True
n,text=left(new);print('ПО НОВОМУ ПРАВИЛУ:',text,f'(снято плоских {len(cut)}, остатков {len(rest)})');sys.exit(bool(n))
