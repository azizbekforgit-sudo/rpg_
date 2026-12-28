"""проверка улиц по кускам: что лежит и стоит внутри проезжей части. PROJ=папка"""
import sys,pickle,collections;sys.path.insert(0,str(__import__('pathlib').Path(__file__).parent))
import os;os.chdir(__import__('pathlib').Path(__file__).resolve().parents[3]);import raster as R,load as LD;from raster import *;import shapely
after=(ROOT/'assets/streets/index.json').exists() and '--before' not in sys.argv;P,cl=LD.visible();ct=City(P,cl);N,L,S=graph();D=pickle.load(open('tools/port/streets_lib/cache/street.pkl','rb'));road=D['road'];shapely.prepare(road);sh=shapely.buffer(road,-.25);shapely.prepare(sh)
tot=collections.Counter()
for l in L:
    if l[4]<3 or l[2]+l[3]==0:continue
    a,b=N[l[0]-1],N[l[1]-1];n=np.hypot(*(b-a))
    if n<1.5:continue
    u=(b-a)/n;v=np.array([-u[1],u[0]]);w=((l[2]+l[3])*l[4]+l[5])*S;t=np.arange(.125,n,.5);o=np.arange(-w/2+.4,w/2-.3,.5);T,O=np.meshgrid(t,o);X=a[0]+u[0]*T+v[0]*O;Z=a[1]+u[1]*T+v[1]*O;m=shapely.contains_xy(sh,X,Z);k,s,ob,h,i=ct.at(X,Z);lv='большие' if l[6] else 'дворы'
    good=(k==1) if not after else ~((h>Y_) & (k>0)) if False else (~(h>.172)|(k==0))
    tot[lv,'всего']+=m.sum();tot[lv,'не асфальт']+=(m&~good).sum()
xz=P[:,[3,11]];mx=np.maximum(np.maximum(np.abs(P[:,0:3]).sum(1),np.abs(P[:,8:11]).sum(1)),ct.h*2);st=(ct.top>.5)&(ct.low<1.6)&(mx<14)&(ct.h*2>.4);ins=np.flatnonzero(st)[shapely.contains_xy(sh,*xz[st].T)]
g=json.load(open(ROOT/'assets/map/green.json'))['chunks'];hd=LD.hide();tr=np.array([(t[1],t[3]) for c in g.values() for t in c['t'] if t[6]!=2]);la=np.array([(l[2],l[4]) for c in g.values() for l in c['l']])
if not after:tr=tr[~hd(*tr.T)];la=la[~hd(*la.T)]
else:la=la[~hd(*la.T)]
print('ПОСЛЕ' if after else 'ДО',{k:f'{100*tot[k,"не асфальт"]/tot[k,"всего"]:.2f}%' for k in('большие','дворы')},'стоячих деталей на полотне',len(ins),'деревьев',int(shapely.contains_xy(sh,*tr.T).sum()),'фонарей',int(shapely.contains_xy(sh,*la.T).sum()),'всего деревьев',len(tr),'деталей',len(P))
if after:
    import re
    from scipy.spatial import cKDTree
    T=cKDTree(np.load('tools/port/streets_lib/cache/prov_p.npy'));nm=pickle.load(open('tools/port/streets_lib/cache/prov_n.pkl','rb'));d,j=T.query(P[ins][:,[3,7,11]]);print(collections.Counter(re.sub(r'\d+','#',nm[k])[:40] if q<.05 else 'новое/сдвинутое' for q,k in zip(d,j)).most_common(12));m=mx[ins];print('крупнее 3 м',int((m>3).sum()));print([(round(P[i,3]),round(P[i,11]),round(mx[i],1),round(ct.low[i],2)) for i in ins[:8]])
    bad,text=R.green_report(ct,road);print(text)
    if bad:raise SystemExit('СТОП: '+text)                                   # build_streets.py на этом встаёт
