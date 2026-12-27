"""откуда деталь: KD-дерево по центру -> имя источника"""
import sys,numpy as np,pickle,collections,json;import pathlib,os;_r=pathlib.Path(__file__).resolve();os.chdir(_r.parents[3]);sys.path[:0]=[str(_r.parents[1]),str(_r.parent)]
import city_new,districts as D
from rbxl import Place
S=1/3.571;pts=[];nm=[]
p=Place('tools/port/source/game_fix.rbxl');memo={}
def path(x):
    x=int(x)
    if x==-1:return()
    if x not in memo:memo[x]=path(p.par[x])+(p.name(x),)
    return memo[x]
for cn in('Part','WedgePart'):
    R,pos=p.get(cn,'CFrame')
    for x,q in zip(p.refs(cn).tolist(),pos):
        a=path(x)
        if len(a)>2 and a[1]=='Map' and a[2]!='CityLight':pts.append(q*S);nm.append('/'.join(a[2:6]))
def add(sp):
    for s in sp:
        for n in s['files']:
            data=json.load(open(f'inbox/buildings/{n}/{n}.json'))
            Y=city_new.turn(0,s['yaw'],0);o=np.array([s['x'],s.get('y',0),s['z']])
            for g in data['GROUPS']:
                for q in g['parts']:pts.append(Y@np.array(q[3:6],float)*S+o);nm.append(n+':'+g['name']+':'+q[7])
add(city_new.places());add([{**d,'files':[f]} for d in D.districts() for f in d['files']])
np.save('tools/port/streets_lib/cache/prov_p.npy',np.array(pts,'f4'));pickle.dump(nm,open('tools/port/streets_lib/cache/prov_n.pkl','wb'));print(len(nm))
# own.npy: имя источника у каждой видимой детали
from scipy.spatial import cKDTree
P=np.load('tools/port/streets_lib/cache/P.npy');d,j=cKDTree(np.array(pts)).query(P[:,[3,7,11]].astype(float));np.save('tools/port/streets_lib/cache/own.npy',np.array([nm[k] if q<.05 else '?' for q,k in zip(d,j)],object),allow_pickle=True)
