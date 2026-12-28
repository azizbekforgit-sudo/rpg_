#!/usr/bin/env python3
"""Третий шаг улиц: из кусков карты и районов вынуть то, что заменила улица, перенести столбы с проезжей части к бордюру, пересадить деревья.
  python tools/port/streets_clean.py [папка проекта]"""
import sys,json
for _s in (sys.stdout,sys.stderr):_s.reconfigure(encoding="utf-8",errors="replace")
import json,math,struct,pathlib,collections,time,pickle,re
import numpy as np,shapely
from shapely import Point,STRtree
from shapely.ops import unary_union,nearest_points
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
sys.path.insert(0,str(pathlib.Path(__file__).parent))
from streets import *
from raster import City,load,graph,srgb
import load as LD
DST=pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else ROOT
t0=time.time();say=lambda *a:print(round(time.time()-t0,1),*a,flush=True)
D=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'));P,cl=load();ct=City(P,cl);N,L,_=graph();own=np.load(ROOT/'tools/port/streets_lib/cache/own.npy',allow_pickle=True)
road,med,lawn,walk,band=(D[k] for k in('road','med','lawn','walk','band'));solid=unary_union([road,med]);prep=shapely.prepare
for g in(road,med,lawn,walk,band,solid):shapely.prepare(g)
drop=np.zeros(len(P),bool);drop[np.load(ROOT/'tools/port/streets_lib/cache/drop.npy')]=True
tree=np.array(['daraxt' in o for o in own]);xz=P[:,[3,11]];pt=shapely.points(xz)
w=np.abs(P[:,0:3]).sum(1);d=np.abs(P[:,8:11]).sum(1);mx=np.maximum(np.maximum(w,d),ct.h*2)
# деревья районов: место ствола, высота, цвет кроны; сами палочки и шары убираем
wood=cl.index('wood');tr=np.flatnonzero(tree&(P[:,17]==wood)&(P[:,16]==1)&(ct.h*2>1.2));ball=np.flatnonzero(tree&(P[:,16]==2));BT=cKDTree(xz[ball]);newt=[]
for i in tr:
    j=ball[BT.query_ball_point(xz[i],2.2)];H=float((ct.top[j]).max()) if len(j) else ct.top[i]*1.6;c=srgb(P[j,12:15]).mean(0) if len(j) else np.array([80,120,60])
    newt.append((xz[i,0],xz[i,1],float(max(0,ct.low[i])),H,bool(c[0]>c[1]*1.1)))
rowt=tree&((P[:,16]==2)|np.isin(P[:,16],(1,)));drop|=rowt;say('деревьев районов',len(newt),'деталей убрано',int(rowt.sum()))
# мелкие стоячие детали: связные группы
from friend import houses;FH=houses(own,P);box_h=(ct.top>.36)&~drop&~tree&~FH
small=np.flatnonzero(box_h&(mx<14)&(ct.top>.36)&~((ct.area>6)&(ct.h*2<.5)&(ct.low<.3)))
near=small[shapely.dwithin(solid,pt[small],3.)];lo=np.column_stack([ct.lo[near,0],ct.low[near],ct.lo[near,1]])-.04;hi=np.column_stack([ct.hi[near,0],ct.top[near],ct.hi[near,1]])+.04
T=STRtree(shapely.box(lo[:,0],lo[:,2],hi[:,0],hi[:,2]));a,b=T.query(T.geometries,'intersects');ok=(a<b)&(lo[a,1]<hi[b,1])&(lo[b,1]<hi[a,1]);a,b=a[ok],b[ok]
nc,lab=connected_components(coo_matrix((np.ones(len(a)),(a,b)),shape=(len(near),)*2),directed=False);say('групп у дорог',nc)
groups=collections.defaultdict(list)
for q,g in enumerate(lab):groups[g].append(near[q])
move={};stat=collections.Counter();edge=None;ES=[LineString(c) for p in polys(solid) for r in [p.exterior]+list(p.interiors) for c in np.lib.stride_tricks.sliding_window_view(np.asarray(r.coords)[:,:2],(2,2))[:,0]];ET=STRtree(ES)
def onedge(x,z):l=ES[ET.nearest(Point(x,z))];q=l.interpolate(l.project(Point(x,z)));return np.array([q.x,q.y])
inroad=lambda x,z,m=0.:shapely.contains_xy(road,x,z)
placed=[]
Bt=STRtree(polys(D['B'],3))
for g,ids in groups.items():
    ids=np.array(ids);foot=ids[ct.low[ids]<.75]
    if not len(foot):
        if len(ids)<3 and inroad(*xz[ids[0]]) and ct.low[ids].min()<4.:drop[ids]=True;stat['висело без опоры']+=1
        continue
    inside=np.array([inroad(*xz[i]) for i in foot]);ext=max(np.ptp(np.r_[ct.lo[ids,0],ct.hi[ids,0]]),np.ptp(np.r_[ct.lo[ids,1],ct.hi[ids,1]]))
    if not inside.any():
        # лежит краем на дороге: длинный забор поперёк
        cross=[i for i in foot if mx[i]>1.2 and shapely.Polygon(ct.poly[i]).buffer(.01).intersection(road).area>.35*max(ct.area[i],.01)]
        for i in cross:drop[i]=True
        stat['забор поперёк']+=len(cross);continue
    if ext>14 or len(ids)>150:                                              # часть забора или большой конструкции: только то, что на дороге
        k=[i for i in ids if inroad(*xz[i]) and ct.low[i]<3.2];drop[k]=True;stat['деталей заборов']+=len(k);continue
    f=xz[foot[inside]].mean(0);q=onedge(*f);v=q-f;n=np.hypot(*v)
    if n<.05 or n>11 or ext>9 and ct.top[ids].max()<2.2:drop[ids]=True;stat['убрано группой']+=1;continue
    v=v/n;half=max(.1,min(.6,(np.ptp(np.r_[ct.lo[foot,0],ct.hi[foot,0]])+np.ptp(np.r_[ct.lo[foot,1],ct.hi[foot,1]]))/4));to=q+v*(CURB_W+.35+half);s=to-f
    side=np.array([-v[1],v[0]]);good=False
    for k,far in[(a,b) for b in(0,.8,1.6) for a in(0,1.5,-1.5,3,-3,5,-5)]:
        c=to+side*k+v*far
        if inroad(*c) or any(inroad(*(xz[i]+c-f)) for i in foot) or any(math.dist(c,p)<1.4 for p in placed[-400:]) or len(Bt.query(Point(c).buffer(.4),'intersects')):continue
        good=True;s=c-f;placed.append(tuple(c));break
    if not good:drop[ids]=True;stat['места нет, убрано']+=1;continue
    yy=(WALK_Y if shapely.contains_xy(band,*(f+s)) else Y)-max(0.,float(ct.low[foot].min()));yy=yy if abs(yy)<.4 else 0.
    for i in ids:move[int(i)]=(s[0],yy,s[1])
    stat['переставлено к бордюру']+=1
# всё, что осталось стоять в полотне мелкими деталями
left=np.flatnonzero(~FH&~drop&(ct.top>.36)&(ct.low<1.5)&(mx<3.)&shapely.contains_xy(road,xz[:,0],xz[:,1])&np.array([int(i) not in move for i in range(len(P))]));drop[left]=True;stat['остатки']+=len(left)
# дворовое на асфальте (дворы, трубы, снаряжение и бортики кольца), любого размера и из любого файла: всё выше 0,5 м. Дома и лавки друга сюда не входят
yard=np.array([bool(re.search(r'hovli|quvur|kopriq_jihoz|kopriq_yer',o.split(':')[0])) for o in own])
stand=np.flatnonzero(yard&~drop&(ct.top>.5)&(ct.low<1.5)&shapely.contains_xy(road,xz[:,0],xz[:,1])&np.array([int(i) not in move for i in range(len(P))]));drop[stand]=True;stat['дворовое на полотне']+=len(stand)
say(dict(stat),'перенесено деталей',len(move))
pickle.dump(dict(drop=np.flatnonzero(drop),move=move),open(ROOT/'tools/port/streets_lib/cache/clean.pkl','wb'))
# переписать куски
keyc=np.column_stack([P[:,[3,7,11]]]);DT=cKDTree(keyc[drop]);mi=np.array(sorted(move));MT=cKDTree(keyc[mi]);mv=np.array([move[i] for i in mi]);cut=[0,0,0]
for d_ in('map','districts'):
    src=ROOT/'assets'/d_;dst=DST/'assets'/d_;idx=json.load(open(src/'index.json'))
    for n in idx['chunks']:
        f=src/f'{n}.nvm'
        if not f.exists():continue
        b=f.read_bytes();g,ns=struct.unpack_from('<2I',b,4);o=12;org=np.zeros(3) if n=='big' else np.array([int(n.split('_')[0])*64.,0,int(n.split('_')[1])*64.]);body=bytearray();gg=0;ch=False
        def work(k,o):
            global ch
            r=np.frombuffer(b,'<f4',k*16,o).reshape(k,16).copy();c=r[:,[3,7,11]].astype(float)+org
            if not k:return r,False
            q=DT.query(c,distance_upper_bound=.012)[0]<.012;e,j=MT.query(c,distance_upper_bound=.012);m=(e<.012)&~q
            r[np.ix_(m,[3,7,11])]+=mv[j[m]].astype('f4');cut[0]+=int(q.sum());cut[1]+=int(m.sum());return r[~q],bool(q.any() or m.any())
        for _ in range(g):
            h=struct.unpack_from('<4I',b,o);r,x=work(h[3],o+16);o+=16+h[3]*64;ch|=x
            if len(r):body+=struct.pack('<4I',*h[:3],len(r))+r.tobytes();gg+=1
        r,x=work(ns,o);ch|=x
        if ch:(dst/f'{n}.nvm').write_bytes(b'NVM1'+struct.pack('<2I',gg,len(r))+bytes(body)+r.tobytes());cut[2]+=1
say('записей снято, сдвинуто, кусков',cut)
# столбы новых светофоров и знаков: с полотна к бордюру (повторно ничего не меняет)
fs=DST/'assets/data/signals.json';SG=json.load(open(fs));shifted=0;polepts=[]
def snap(p,gap):
    global shifted
    q=onedge(p[0],p[1]);v=q-np.array(p[:2]);n=np.hypot(*v);inside=inroad(p[0],p[1])
    if inside or n<gap-.05:                                                  # с полотна уходит любой столб, как бы далеко ни был бордюр
        o=(v if inside else -v)/max(n,1e-6);p[0],p[1]=round(float(q[0]+o[0]*gap),2),round(float(q[1]+o[1]*gap),2);shifted+=1
    polepts.append((p[0],p[1]))
for j in SG['junctions']:
    for w_ in j['ways']:
        for q in ([w_['mast']] if 'mast' in w_ else []):
            if inroad(*q[:2]) and np.hypot(*(onedge(*q[:2])-q[:2]))>1.5:q[:2]=w_['pole'][:2]           # далеко в полотне: ставим заново от места подъезда
            snap(q,CURB_W+.5)
        for q in w_.get('poles',[]):snap(q,CURB_W+.4)
    for w_ in j.get('walks',[]):
        for q,e_ in zip(w_.get('heads',[]),(w_['a'],w_['b'])):
            if inroad(*q[:2]) and np.hypot(*(onedge(*q[:2])-q[:2]))>1.5:q[:2]=e_[:2]                    # к своему концу зебры
            snap(q,CURB_W+.35)
for g_ in SG.get('signs',[]):
    q=[g_[1],g_[2]];snap(q,CURB_W+.4);g_[1],g_[2]=q
json.dump(SG,open(fs,'w'),ensure_ascii=False,separators=(',',':'));say('столбов светофоров и знаков сдвинуто',shifted,'осталось на полотне',sum(bool(inroad(*q)) for q in polepts))
left=[(round(float(q[0]),1),round(float(q[1]),1)) for q in polepts if inroad(*q)]
if left:raise SystemExit(f'СТОП: столбы на полотне: {len(left)}, места (x, z): {left[:10]}')      # build_streets.py на этом встаёт
# деревья: единый список green.json. породы 10 чинара 11 карагач 12 тополь 13 шелковица 14 катальпа 1 ель 2 куст
G=json.load(open(ROOT/'assets/map/green.json'));hid=LD.hide();rb=cKDTree(json.load(open(ROOT/'assets/data/road_blocks.json'))['posts']);lampxy=[];keep=[];rng=np.random.default_rng(7);cnt=collections.Counter()
STREETBAND=unary_union([lawn,med,walk]);shapely.prepare(STREETBAND)
Hs=lambda x,z,y:LAWN_Y if shapely.contains_xy(lawn,x,z) or shapely.contains_xy(med,x,z) else WALK_Y if shapely.contains_xy(walk,x,z) else y
for c in G['chunks'].values():
    nl=[]
    for l in c['l']:                                                        # фонари: с полотна к бордюру
        x,z=l[2],l[4]
        if inroad(x,z) or shapely.contains_xy(walk,x,z):
            q=onedge(x,z);v=q-(x,z);v=v if inroad(x,z) else -v;m=np.hypot(*v)
            if m>9 and inroad(x,z):cnt['фонарь убран']+=1;continue
            if m>.02:q=q+v/m*(CURB_W+.55);x,z=float(q[0]),float(q[1]);cnt['фонарь к бордюру']+=1
        l=[l[0],l[1],round(x,2),round(Hs(x,z,l[3]),2),round(z,2),l[5]];nl.append(l);lampxy.append((x,z))
    c['l']=nl
def species(x,z):v=math.sin(x*.0031+1.3)*math.sin(z*.0027+.4);return 14 if v>.32 else 11 if v>-.12 else 10 if v>-.5 else 13
old=[(t[1],t[3],t[2],t[4],int(t[6]),t[0]) for c in G['chunks'].values() for t in c['t']]
ok=~hid(np.array([o[0] for o in old]),np.array([o[1] for o in old]))
allt=[(x,z,y,yaw,k if k in(1,2) else 12 if i%9==3 else species(x,z),i,.0) for (x,z,y,yaw,k,i),q in zip(old,ok) if q]
nid=max(o[5] for o in old)+1
for x,z,y,H,gold in newt:allt.append((x,z,y,(x*7+z*13)%6.283,12 if nid%11==4 else species(x,z),nid,H));nid+=1
lawnin=lawn.buffer(-.5);shapely.prepare(lawnin);row=[]                                                                      # рядовая посадка в газоне больших улиц, шаг 7 м
lampT=cKDTree(lampxy);pl=cKDTree((placed+polepts) or [(0,0)])
for lv in(2,1,0):
    c=closing(D['U'][lv],{2:6,1:5,0:2.5}[lv]).buffer(CURB_W+LAWN[lv]*.55)
    for p in polys(c):
        for r in [p.exterior]+list(p.interiors):
            s=3.
            while s<r.length:
                q=r.interpolate(s);s+=7. if lv else 9.
                if shapely.contains_xy(lawnin,q.x,q.y) and lampT.query((q.x,q.y))[0]>2.6 and pl.query((q.x,q.y))[0]>1.8:row.append((q.x,q.y))
say('рядовых мест',len(row));RT=cKDTree(row)
# перед светофором-аркой 32 м без деревьев: крона не закрывает огни (лицо модели в -Z)
MA=np.array([w_['mast'][:3] for j in SG['junctions'] for w_ in j['ways'] if 'mast' in w_] or [[1e9,1e9,0]])
def blocks(x,z):
    d=np.array([x,z])-MA[:,:2];f=np.column_stack([-np.sin(MA[:,2]),-np.cos(MA[:,2])]);a=(d*f).sum(1);b=np.abs(d[:,0]*f[:,1]-d[:,1]*f[:,0]);return bool(((a>-3)&(a<32)&(b<6)).any())
out=[]
for t in allt:
    x,z=t[0],t[1]
    if inroad(x,z):cnt['дерево с полотна']+=1;continue
    if t[4]!=2 and blocks(x,z):cnt['закрывало светофор']+=1;continue
    if shapely.contains_xy(med,x,z):
        if t[4]!=2:cnt['дерево с острова']+=1;continue
    elif shapely.contains_xy(STREETBAND,x,z) or RT.query((x,z))[0]<4.:cnt['заменено рядом']+=1;continue
    out.append(t)
for x,z in row:
  if not blocks(x,z):out.append((x,z,LAWN_Y,(x*3+z*5)%6.283,species(x,z),nid,0.));nid+=1
for p in polys(med,30):                                                    # остров: стриженые кусты и редкие ели
    r=shapely.minimum_rotated_rectangle(p);c=np.asarray(r.exterior.coords);e=(c[1]-c[0]) if math.dist(c[0],c[1])>math.dist(c[1],c[2]) else (c[2]-c[1]);ln=np.hypot(*e);cen=c[:4].mean(0)
    if p.area/ln<1.4:continue
    for k,s in enumerate(np.arange(-ln/2+4,ln/2-4,3.4)):
        q=cen+e/ln*s
        if p.boundary.distance(Point(q))>.6 and p.contains(Point(q)):out.append((q[0],q[1],LAWN_Y,(k*1.7)%6.283,2,nid,0.));nid+=1
xy=np.array([t[:2] for t in out]);T=cKDTree(xy);kill=set()
for i,j in sorted(T.query_pairs(2.2)):
    if i not in kill and j not in kill and not(out[i][4]==2 and out[j][4]==2):kill.add(j if out[j][5]<out[i][5] else i)
cnt['двойные']=len(kill)
for c in G['chunks'].values():c['t']=[]
for i,(x,z,y,yaw,k,id_,H) in enumerate(out):
    if i in kill:continue
    key='%d_%d'%(math.floor(x/64),math.floor(z/64));G['chunks'].setdefault(key,{'t':[],'l':[]})['t'].append([int(id_),round(float(x),2),round(float(Hs(x,z,y)),2),round(float(z),2),round(float(yaw),2),round(float(min(1.35,max(.55,H/8.5))) if H else 1.,2),int(k)]);cnt['порода %d'%k]+=1
json.dump(G,open(DST/'assets/map/green.json','w'),separators=(',',':'));say(dict(cnt))
