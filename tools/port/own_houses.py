#!/usr/bin/env python3
"""Высокие дома Умара (тип U, план 21): дом остаётся его, добавляются настоящие окна и подъезды с лестницей.
Шаг build_streets.py сразу после blocks.py. Пишет assets/blocks/own.json, строки U в places.json, docs/plan21/HOUSES.md и куски карты.
  python tools/port/own_houses.py [папка проекта] [--dry]      --dry: только посчитать и напечатать, assets не меняется
Повторный запуск даёт то же самое: перед работой возвращает файлы, которые сам изменил в прошлый раз (streets_lib/cache/own_before).
Оси дома: a вдоль (+X), y вверх, b поперёк (+Z в сторону side = 1). Числа лестницы: scripts/world/house_stairs.gd."""
import collections,hashlib,json,math,pathlib,pickle,shutil,struct,sys,time,zlib
for _s in(sys.stdout,sys.stderr):_s.reconfigure(encoding='utf-8',errors='replace')
import numpy as np,cv2,shapely
from scipy.spatial import cKDTree
HERE=pathlib.Path(__file__).resolve().parent;ROOT=HERE.parents[1];CACHE=HERE/'streets_lib/cache'
sys.path[:0]=[str(HERE),str(HERE/'streets_lib')]
from blocks import owned,houses
from friend import NOT
from raster import srgb
import load as assets
CELL,CHUNK,BIG=192,64.,60.
# лестница (HouseStairs, HouseKit): числа не менять
LOW,H,SW,SD=.9,2.8,2.84,5.7            # цоколь, этаж, шахта со стенами
DOOR_OFF,DOOR_W,DOOR_H=.61,1.1,2.1
FRONT=.15                              # передняя стена шахты; внутренняя грань модели на 0,2 м от лица, поэтому грани не совпадают
SWIN_W,SWIN_H,SWIN_Y=1.3,1.,1.8        # окно лестницы и его низ над полом этажа
PORTAL_H,CANOPY_Y=2.28,2.36            # над дверью плоская стена: здесь лампа и номер
NEAR=2.2                               # деталь дома: середина в контуре тела + столько
# окна
RES=.05                                # м, клетка снимка фасада
WIDE,STEP,PIER=2.4,1.8,.45             # клетка шире WIDE: round(ширина/STEP) окон с простенками PIER
WIN_H,SILL=1.6,.8
FLAT=.6                                # деталь выступает дальше: балкон или эркер
GLASS=[(66,84,104),(48,74,120)]        # цвета стекла Умара
SHOPDOOR=[(205,205,200)]               # дверь магазина
PANE=(46,66,92);WHITE=(238,237,232);FRAME=(240,240,238);DARKF=(70,50,40);GREY=(168,170,170)
ROW=10.8                               # м, ряд окон издали не длиннее: 6 окон по 1,8 м
FAR,WINDOW,FINE=3,4,2                  # «даль» в .nvm: ряд окон издали, само окно, мелочь (city.gd, договорено с D2)
SEVEN={'shoh_uylar_1':(9.2,15.)}       # семь этажей по слову Азиза: два ряда окон (м по высоте) убираются
EDGE,EVERY,SHIFT=3.,22.,4.

def lin(c):c=np.asarray(c,float)/255;return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
GLASS_L=lin(GLASS);SHOP_L=lin(SHOPDOOR)
def is_col(c,pal):return(np.abs(c[:,None,:3]-pal[None]).max(2)<.012).any(1)

# ===== куски карты =====
class World:
    """все детали (vis) и столкновения (sol) обеих карт одним массивом: базис с размерами, середина, цвет"""
    def __init__(s,A):
        s.A=A;s.buf={};R=[];K=[];S=[];SK=[];s.names=[]
        for d in('map','districts'):
            ix=json.load(open(A/d/'index.json'));s.cl=ix['classes']
            for n in ix['chunks']:
                f=A/d/f'{n}.nvm'
                if not f.exists():continue
                o3=org(n);b=f.read_bytes();g,ns=struct.unpack_from('<2I',b,4);o=12;k=len(s.names);s.names.append((d,n))
                for j in range(g):
                    h=struct.unpack_from('<4I',b,o);r=np.frombuffer(b,'<f4',h[3]*16,o+16).reshape(-1,16);o+=16+h[3]*64
                    r=r.astype(float);r[:,[3,7,11]]+=o3;R.append(r);K.append(np.column_stack([np.full((len(r),1),v) for v in(k,j,*h[:3])]+[np.arange(len(r))[:,None]]) if len(r) else np.zeros((0,6),int))
                r=np.frombuffer(b,'<f4',ns*16,o).reshape(-1,16).astype(float);r[:,[3,7,11]]+=o3;S.append(r);SK.append(np.column_stack([np.full(ns,k),np.arange(ns)]))
        s.R=np.concatenate(R);s.K=np.concatenate(K).astype(int);S=np.concatenate(S);s.SK=np.concatenate(SK).astype(int);s.S0=S
        s.sh=s.K[:,2];s.c=s.K[:,3];s.lod=s.K[:,4];s.dir=np.array([d=='districts' for d,_ in s.names])[s.K[:,0]]
        s.big=np.array([n=='big' for _,n in s.names])[s.K[:,0]]
        T=S.copy();T[:,[0,4,8]]*=S[:,[12]];T[:,[1,5,9]]*=S[:,[13]];T[:,[2,6,10]]*=S[:,[14]];T[:,12:]=0;s.S=T;s.ssh=S[:,15].astype(int);s.sdir=np.array([d=='districts' for d,_ in s.names])[s.SK[:,0]]
        s.n0,s.m0=len(s.R),len(s.S)
        inside=assets.hide()                              # спрятано под районами: этого в игре нет
        def hid(P,dist,big):
            ex=np.abs(P[:,0:3]).sum(1);hy=np.abs(P[:,4:7]).sum(1);ez=np.abs(P[:,8:11]).sum(1)
            m=~dist&inside(P[:,3],P[:,11])&~((hy<.6)&(np.minimum(ex,ez)>30)&(P[:,7]<1))
            for i in np.flatnonzero(m&big):                                       # длинная прячется, только если под районом вся (как в load.visible)
                a,b=np.meshgrid(np.linspace(-.49,.49,max(2,math.ceil(ex[i]/4)+1)),np.linspace(-.49,.49,max(2,math.ceil(ez[i]/4)+1)));m[i]=inside(P[i,3]+ex[i]*a.ravel(),P[i,11]+ez[i]*b.ravel()).all()
            return m
        s.dead=hid(s.R,s.dir,s.big);s.sdead=hid(s.S,s.sdir,np.array([n=='big' for _,n in s.names])[s.SK[:,0]]);s.hid,s.shid=s.dead.copy(),s.sdead.copy()
        s.index()
    def index(s):
        s.tree=cKDTree(s.R[:,[3,11]]);s.stree=cKDTree(s.S[:,[3,11]]);s.tn,s.sn=len(s.R),len(s.S)
        w=np.maximum(np.abs(s.R[:,0:3]).sum(1),np.abs(s.R[:,8:11]).sum(1));s.long=np.flatnonzero(w>7);s.ltree=cKDTree(s.R[s.long][:,[3,11]])
        w=np.maximum(np.abs(s.S[:,0:3]).sum(1),np.abs(s.S[:,8:11]).sum(1));s.slong=np.flatnonzero(w>7);s.sltree=cKDTree(s.S[s.slong][:,[3,11]])
    def near(s,x,z,r,solid=False):
        """живые детали, середина ближе r, длинные ближе r+70"""
        if len(s.R)-s.tn>25000:s.index()
        R,t,n,L,lt,dead=(s.S,s.stree,s.sn,s.slong,s.sltree,s.sdead) if solid else(s.R,s.tree,s.tn,s.long,s.ltree,s.dead)
        i=np.array(t.query_ball_point((x,z),r),int);l=L[np.array(lt.query_ball_point((x,z),r+70),int)];e=n+np.flatnonzero(np.hypot(R[n:,3]-x,R[n:,11]-z)<r+70)
        i=np.unique(np.concatenate([i,l,e])).astype(int);return i[~dead[i]]
    def grow(s,names,cols):
        """дописать строки в массивы. Запас места удваивается: копировать миллион строк на каждую деталь долго"""
        n=len(getattr(s,names[0]));k=len(cols[0])
        for a,v in zip(names,cols):
            old=getattr(s,a);buf=s.buf.get(a)
            if buf is None or old.base is not buf or len(buf)<n+k:buf=np.empty((max(n+k,int(n*1.3))+1000,*old.shape[1:]),old.dtype);buf[:n]=old;s.buf[a]=buf
            buf[n:n+k]=v;setattr(s,a,buf[:n+k])
        return np.arange(n,n+k)
    def add(s,R,sh,c,lod,dist):
        n=len(R)
        return s.grow(('R','sh','c','lod','dir','big','dead'),(R,sh,c,lod,np.broadcast_to(dist,n),np.zeros(n,bool),np.zeros(n,bool))) if n else np.zeros(0,int)
    def add_solid(s,R,sh,dist):
        n=len(R)
        if n:s.grow(('S','ssh','sdir','sdead'),(R,sh,np.broadcast_to(dist,n),np.zeros(n,bool)))
def org(n):return np.zeros(3) if n=='big' else np.array([int(n.split('_')[0])*CHUNK,0,int(n.split('_')[1])*CHUNK])

# ===== дом =====
class Local:
    """детали в осях дома: c середина (a, y, b), e полуразмеры по осям дома, flat: коробка стоит ровно по осям"""
    def __init__(s,h,R,sh):
        s.Q=np.array([[math.cos(h['yaw']),0,math.sin(h['yaw'])],[0,1,0],[-math.sin(h['yaw']),0,math.cos(h['yaw'])]])      # столбцы: вдоль, вверх, поперёк
        s.o=np.array([h['x'],0,h['z']]);s.set(R,sh)
    def set(s,R,sh):
        M=R[:,[0,1,2,4,5,6,8,9,10]].reshape(-1,3,3);s.L=np.einsum('ji,njk->nik',s.Q,M);s.c=(R[:,[3,7,11]]-s.o)@s.Q;s.e=np.abs(s.L).sum(2)/2
        t=np.abs(s.L);s.flat=(sh==0)&((t.sum(1)-t.max(1)<.15).all(1));s.lo,s.hi=s.c-s.e,s.c+s.e      # градус поворота на 80 м это уже 1,4 м
def rows(Q,o,c,size,rgb,alpha=1.,turn=None):
    """строка карты для коробки: c середина в осях дома, size (вдоль X, Y, Z своих осей)"""
    R=Q if turn is None else Q@turn;B=R*np.asarray(size,float)[None,:];p=o+Q@np.asarray(c,float)
    return np.r_[np.column_stack([B,p]).ravel(),lin(rgb) if not isinstance(rgb,np.ndarray) else rgb[:3],alpha]
def minus(lo,hi,vlo,vhi):
    """коробка минус объём -> куски"""
    out=[];lo,hi=lo.copy(),hi.copy()
    for k in(0,2,1):
        if lo[k]<vlo[k]-1e-6:q=hi.copy();q[k]=vlo[k];out.append((lo.copy(),q));lo[k]=vlo[k]
        if hi[k]>vhi[k]+1e-6:q=lo.copy();q[k]=vhi[k];out.append((q,hi.copy()));hi[k]=vhi[k]
    return[(a,b) for a,b in out if (b-a).min()>.015]
def cut(W,h,vol,allow,solid=False):
    """вычесть объём vol=(lo,hi) из деталей дома. allow(номера, Local) -> какие можно. Возвращает номера, которые мешают и не режутся"""
    lo,hi=np.array(vol[0]),np.array(vol[1]);mid=(lo+hi)/2;r=np.linalg.norm((hi-lo)[[0,2]])/2;L=Local(h,np.zeros((0,16)),np.zeros(0,int));p=L.o+L.Q@mid
    i=W.near(p[0],p[2],r+16,solid);R,sh=(W.S,W.ssh) if solid else(W.R,W.sh);L.set(R[i],sh[i])
    m=((L.lo<hi-.004)&(L.hi>lo+.004)).all(1);i=i[m]
    if not len(i):return i
    L.set(R[i],sh[i]);ok=allow(i,L);left=[]
    A=[];G=[]
    for k in range(len(i)):
        if not ok[k]:left+=[i[k]]*bool(L.hi[k,1]>lo[1]+.15 and overlap(corners(L,k,sh[i[k]]),L.lo[k,1],L.hi[k,1],lo,hi));continue
        if not L.flat[k]:
            if np.linalg.norm(L.L[k],axis=0).max()<4 or((L.c[k]>lo-.3)&(L.c[k]<hi+.3)).all():(W.sdead if solid else W.dead)[i[k]]=True      # косая мелочь снимается целиком
            else:
                if L.hi[k,1]>lo[1]+.15:left+=[i[k]]*overlap(corners(L,k,sh[i[k]]),L.lo[k,1],L.hi[k,1],lo,hi)      # ниже: тротуар
            continue
        (W.sdead if solid else W.dead)[i[k]]=True
        for a,b in minus(L.lo[k],L.hi[k],lo,hi):
            r_=rows(L.Q,L.o,(a+b)/2,b-a,R[i[k],12:15],R[i[k],15]);A.append(r_);G.append(i[k])
    if A:
        A,G=np.array(A),np.array(G)
        if solid:W.add_solid(A,W.ssh[G],W.sdir[G])
        else:W.add(A,W.sh[G],W.c[G],W.lod[G],W.dir[G])
    return np.array(left,int)
def corners(L,k,form=0):
    if form and (L.e[k,0]-L.e[k,2])**2<1e-4:t=np.linspace(0,2*math.pi,25)[:-1];return L.c[k][[0,2]]+L.e[k,0]*np.column_stack([np.cos(t),np.sin(t)])      # круглая в плане
    t=np.array([[-.5,-.5],[.5,-.5],[.5,.5],[-.5,.5]]);X=L.L[k][:,[0,2]][[0,2]];return t@X.T+L.c[k][[0,2]] if abs(np.linalg.det(X))>1e-6 else np.array([L.lo[k][[0,2]],[L.hi[k,0],L.lo[k,2]],L.hi[k][[0,2]],[L.lo[k,0],L.hi[k,2]]])
def overlap(q,y0,y1,lo,hi):
    return bool(y0<hi[1]-.01 and y1>lo[1]+.01 and shapely.Polygon(q).convex_hull.intersection(shapely.box(lo[0],lo[2],hi[0],hi[2])).area>.01)

SIDES=(('b',1),('b',-1),('a',1),('a',-1))
class Wall:
    """стена тела: x вдоль стены в осях дома, d наружу от лица"""
    def __init__(s,ax,sg,body):
        s.ax,s.sg=ax,sg;k,j=(2,0) if ax=='b' else(0,2);s.k,s.j=k,j;s.face=body[1][k] if sg>0 else body[0][k];s.x0,s.x1=body[0][j],body[1][j];s.y0,s.top=body[0][1],body[1][1]
        n=np.zeros(3);n[k]=sg;s.n=n;s.T=np.column_stack([np.cross([0,1,0],n),[0,1,0],n])
    def d(s,v):return(v-s.face)*s.sg
    def span(s,L):
        """x0, x1, y0, y1, ближняя и дальняя глубина деталей"""
        a,b=s.d(L.lo[:,s.k]),s.d(L.hi[:,s.k]);return L.lo[:,s.j],L.hi[:,s.j],L.lo[:,1],L.hi[:,1],np.minimum(a,b),np.maximum(a,b)
    def at(s,x,y,d):c=np.zeros(3);c[s.j]=x;c[1]=y;c[s.k]=s.face+s.sg*d;return c
    def vol(s,x0,x1,y0,y1,d0,d1):
        lo,hi=np.zeros(3),np.zeros(3);lo[s.j],hi[s.j],lo[1],hi[1]=x0,x1,y0,y1;q=sorted((s.face+s.sg*d0,s.face+s.sg*d1));lo[s.k],hi[s.k]=q;return lo,hi

class Out:
    """новые детали: копятся и дописываются в куски в конце"""
    def __init__(s,W):s.W=W;s.R=[];s.G=[];s.S=[];s.SG=[];s.cl={n:i for i,n in enumerate(W.cl)}
    def clear(s,placed):
        """окна соседа, нарисованные до того, как здесь вырезали шахту"""
        if not s.R:return
        R=np.array(s.R);t=cKDTree(R[:,[3,11]]);bad=set()
        for x,z,g,top in placed:i=np.array(t.query_ball_point((x,z),4),int);bad|=set(i[shapely.contains_xy(g,R[i,3],R[i,11])&(R[i,7]<top)].tolist())
        s.R=[r for k,r in enumerate(s.R) if k not in bad];s.G=[r for k,r in enumerate(s.G) if k not in bad]
    def box(s,L,w,dist,x,y,d,W_,H_,D,rgb,kind='stone',lod=1,solid=False):
        """x, y середина; d ближняя к стене грань"""
        c=w.at(x,y,d+D/2);r=rows(L.Q,L.o,c,(W_,H_,D),rgb,turn=w.T);s.R.append(r);s.G.append((0,s.cl[kind],lod,dist))
        if solid:q=rows(L.Q,L.o,c,(1,1,1),(0,0,0),turn=w.T);q[12:16]=W_,H_,D,0;s.S.append(q);s.SG.append(dist)

# ===== снимок фасада: где видно стекло =====
def paint(w,L,idx,order_by,hole=None):
    """номер ближайшей к улице детали в каждой клетке стены, -1 пусто"""
    n,m=max(1,round((w.x1-w.x0)/RES)),max(1,round((w.top-w.y0)/RES));im=np.full((m,n),-1,np.int32)
    for k in idx[np.argsort(order_by,kind='stable')]:
        if L.flat[k] or L.sh[k]!=0 and L.round[k]:
            a,b,c,d=[int(round(v)) for v in((L.lo[k,w.j]-w.x0)/RES,(L.hi[k,w.j]-w.x0)/RES,(L.lo[k,1]-w.y0)/RES,(L.hi[k,1]-w.y0)/RES)]
            im[max(0,c):max(0,d),max(0,a):max(0,b)]=k
        else:
            t=np.array([[x,y,z] for x in(-.5,.5) for y in(-.5,.5) for z in(-.5,.5)]);p=t@L.L[k].T+L.c[k];q=cv2.convexHull(np.column_stack([(p[:,w.j]-w.x0)/RES,(p[:,1]-w.y0)/RES]).astype(np.float32))
            cv2.fillConvexPoly(im,np.round(q).astype(np.int32),int(k))
    return im
def rects(mask):
    """область -> прямоугольники (x0, x1, y0, y1) в клетках: каждый раз самый большой"""
    out=[]
    n,lab,st,_=cv2.connectedComponentsWithStats(mask.astype(np.uint8),connectivity=4)
    for k in range(1,n):
        x,y,ww,hh,ar=st[k]
        if ar<60:continue
        m=lab[y:y+hh,x:x+ww]==k
        if ar==ww*hh:out.append((x,x+ww,y,y+hh));continue
        cx=np.r_[0,1+np.flatnonzero((m[:,1:]!=m[:,:-1]).any(0)),ww];cy=np.r_[0,1+np.flatnonzero((m[1:]!=m[:-1]).any(1)),hh];g=m[np.ix_(cy[:-1],cx[:-1])].copy()
        while g.any():
            best=(0,)
            up=np.zeros(g.shape[1]);top=np.zeros(g.shape[1],int)
            for j in range(g.shape[0]):
                up=np.where(g[j],up+cy[j+1]-cy[j],0);top=np.where(g[j],top,j+1)
                for a in np.flatnonzero(up):
                    low=1e9;t=0
                    for b in range(a,g.shape[1]):
                        if up[b]==0:break
                        low=min(low,up[b]);t=max(t,top[b]);s=low*(cx[b+1]-cx[a])
                        if s>best[0]:best=(s,a,b+1,t,j+1)
            if best[0]<60:break
            _,a,b,t,j=best;out.append((x+cx[a],x+cx[b],y+cy[t],y+cy[j]));g[t:j,a:b]=False
    return out

def shops(w,L,signs,gap=.8):
    """участки первого этажа с вывесками и витринами: их не трогаем"""
    z=[]
    for s in signs:
        c=(np.array(s['pos'])-L.o)@L.Q;n=np.array(s['normal'])@L.Q
        if s['w']<20 and -.5<w.d(c[w.k])<4 and n[w.k]*w.sg>.7 and s['pos'][1]<4.8 and w.x0-1<c[w.j]<w.x1+1:z.append((c[w.j]-s['w']/2-gap,c[w.j]+s['w']/2+gap))
    return z

def main():
    t0=time.time();args=[a for a in sys.argv[1:] if a!='--dry'];dry='--dry' in sys.argv;DST=pathlib.Path(args[0]) if args else ROOT;A=DST/'assets'
    keep=Keep(DST)
    if not dry:keep.restore()
    assets.A=A;W=World(A);P=np.load(CACHE/'P.npy').astype(float);own=np.load(CACHE/'own.npy',allow_pickle=True)
    HH=owned();W=returned(W,HH,P,own,dry)
    file_=np.array([o.split(':')[0] if ':' in o else o for o in own],object);PT=cKDTree(P[:,[3,7,11]])
    street=pickle.load(open(CACHE/'street.pkl','rb'));road,walk=street['road'],street['street'];shapely.prepare(road);shapely.prepare(walk)
    looks={};f=ROOT/'docs/plan21/looks.json'
    if f.exists():looks=twins(json.load(open(f,encoding='utf-8')),HH)
    ex={d:json.load(open(A/d/'extra.json',encoding='utf-8')) for d in('map','districts') if(A/d/'extra.json').exists()}
    signs=[s for e in ex.values() for c in e.values() for s in c.get('signs',[])];SX=np.array([[s['pos'][0],s['pos'][2]] for s in signs]).reshape(-1,2)
    out=Out(W);B=Builder(W,out,PT,file_,P,road,walk,signs,SX,looks);B.wings=wings(HH);B.ex=ex
    B.others=[h for h in houses()];cells=collections.defaultdict(list);table=[];none=[]
    for h in HH:
        r=B.house(h)
        if r is None:none.append(h['id']);continue
        table.append(r)
        cells['%d_%d'%(math.floor(r['x']/CELL),math.floor(r['z']/CELL))].append({k:r[k] for k in('id','x','y','z','yaw','length','width','floors','shafts')})
    out.clear(B.placed);st=B.stat;kinds=collections.Counter(r['sign'] for r in table)
    print('домов U',len(table),'| пропущены (нет стены для подъезда или стоит дом друга):',none,'| подъездов',sum(len(r['shafts']) for r in table),'| окон',st['окон'],'| балконных дверей',st['балконных дверей'],f'| {time.time()-t0:.0f} с')
    print('без подъезда:',[r['id'] for r in table if not r['shafts']])
    print('прочее:',{k:v for k,v in st.items() if k not in('окон','балконных дверей')})
    print('новых деталей',len(out.R)+len(W.R)-W.n0,'снято',int((W.dead[:W.n0]&~W.hid).sum()),'| разных подписей',len(kinds),'самая большая группа',max(kinds.values()))
    for t in B.notes:print('  ',t)
    if len(kinds)<100:raise SystemExit('СТОП: разных домов меньше 100, это ошибка разбора')
    if dry:return
    write_md(table,none,looks);keep.write(W,out,A,ex,B,cells,table,none)
    print(f'записано, {time.time()-t0:.0f} с')

def returned(W,HH,P,own,dry):
    """прошлая сборка сняла детали этих домов: для --dry берём их из чистой карты. При настоящей сборке их снимать некому, поэтому это ошибка.
    Дома старой карты (id с «/») при сборке перестраивает houses.py: их старых деталей там и не должно быть, в ошибку они не идут"""
    fs={h['id'].split(':')[0] for h in HH if '/' not in h['id']};m=np.array([o.split(':')[0] in fs for o in own])
    tall=np.abs(P[:,4:7]).sum(1)/2
    bits=(own=='?')&(P[:,7]+tall>1.)                                               # деталь длиннее 60 м разрезана, имени файла у куска нет: берём по месту
    was=np.zeros(len(P),bool)                                                      # детали домов старой карты
    for h in HH:
        d=P[:,[3,11]]-(h['x'],h['z']);c,s=math.cos(h['yaw']),math.sin(h['yaw']);near=(np.abs(d@(c,-s))<h['length']/2+.5)&(np.abs(d@(s,c))<h['width']/2+.5)
        if '/' not in h['id']:m|=near&bits
        else:z,b=h['id'].split('/');k=np.flatnonzero(near);was[k]|=np.array([o.startswith(z+'/') and '/'+b+'/' in o+'/' for o in own[k]],bool)
    f=CACHE/'drop.npy'
    if f.exists():d=np.load(f);m[d[d<len(P)]]=was[d[d<len(P)]]=False
    was&=~m;friend=int(m.sum());i=np.flatnonzero(m|was);d=cKDTree(W.R[~W.dead][:,[3,7,11]]).query(P[i][:,[3,7,11]],distance_upper_bound=.05)[0];i=i[d>.05]
    ok=np.zeros(len(i),bool)
    for h in HH:ok|=np.hypot(P[i,3]-h['x'],P[i,11]-h['z'])<math.hypot(h['length'],h['width'])/2+3
    i=i[ok];lost=int(m[i].sum());print('деталей домов U, которых нет в этой карте:',lost,'из',friend,'| у домов старой карты',len(i)-lost)
    if lost>.1*friend:                                                             # сняты целые дома, а не мелочь, убранная с улицы
        if not dry:raise SystemExit('СТОП: дома U сняты прошлой сборкой. Сначала blocks.py на чистой карте (build_streets.py)')
        print('  карта старая: для расчёта беру их из чистой карты')
        R=P[i,:16];W.add(R,P[i,16].astype(int),P[i,17].astype(int),np.zeros(len(i),int),P[i,19]>0);S=R.copy();S[:,12:]=0;W.add_solid(S,P[i,16].astype(int),P[i,19]>0);W.n0,W.m0=len(W.R),len(W.S);W.index();W.hid=np.r_[W.hid,np.zeros(len(i),bool)]
    return W

def twins(looks,HH):
    """у двух и больше домов одного файла одинаковые цвета по фото: остальные дома этого файла их близнецы, красим так же"""
    G=collections.defaultdict(list)
    for k,v in looks.items():
        if ':' in k:G[k.split(':')[0]].append(v)
    c=lambda v:[v.get(n) for n in('wall','trim','balcony')]
    for h in HH:
        g=G.get(h['id'].split(':')[0],[])
        if h['id'] not in looks and len(g)>1 and all(c(v)==c(g[0]) for v in g):looks[h['id']]=g[0]
    return looks
def wings(HH):
    """трёхкрылые дома: крыло -> середина тройки (там круглая башня)"""
    T=[h for h in HH if h['floors']==10 and 24<h['length']<46 and h['width']<15];out={}
    for h in T:
        n=[o for o in T if o is not h and math.dist((o['x'],o['z']),(h['x'],h['z']))<48 and abs(math.sin(o['yaw']-h['yaw']))>.5]
        n=sorted(n,key=lambda o:math.dist((o['x'],o['z']),(h['x'],h['z'])))[:2]
        if n:
            # линии осей крыльев сходятся в башне
            u,v=(math.cos(h['yaw']),-math.sin(h['yaw'])),(math.cos(n[0]['yaw']),-math.sin(n[0]['yaw']));M=np.array([[u[0],-v[0]],[u[1],-v[1]]]);t=np.linalg.solve(M,[n[0]['x']-h['x'],n[0]['z']-h['z']])[0]
            if abs(t)<h['length']/2+12:out[h['id']]=(h['x']+u[0]*t,h['z']+u[1]*t)
    return out

class Builder:
    def __init__(s,W,out,PT,file_,P,road,walk,signs,SX,looks):
        s.W,s.out,s.PT,s.file,s.P,s.road,s.walk,s.signs,s.SX,s.looks=W,out,PT,file_,P,road,walk,signs,SX,looks;s.stat=collections.Counter();s.notes=[];s.ways=[]
        s.placed=[];s.name={};s.hole=[];s.why=collections.Counter()
    def names(s,i):
        """из какого файла деталь: по чистой карте; '+' это новая деталь houses.py или наша"""
        d,j=s.PT.query(s.W.R[i][:,[3,7,11]],distance_upper_bound=.05);r=np.full(len(i),'+',object);m=d<.05;r[m]=s.file[j[m]]
        for k,q in enumerate(i):
            if q in s.name:r[k]=s.name[q]
        return r
    def take(s,h,pad=5.):
        i=s.W.near(h['x'],h['z'],math.hypot(h['length'],h['width'])/2+pad);L=Local(h,s.W.R[i],s.W.sh[i]);L.i=i
        m=(L.hi[:,0]>-h['length']/2-pad)&(L.lo[:,0]<h['length']/2+pad)&(L.hi[:,2]>-h['width']/2-pad)&(L.lo[:,2]<h['width']/2+pad)
        i=i[m];L.set(s.W.R[i],s.W.sh[i]);L.i=i;L.sh=s.W.sh[i];L.round=(L.sh==1)&(np.abs(L.L[:,1,0])>.9*np.sqrt((L.L[:,:,0]**2).sum(1)));L.col=s.W.R[i,12:15];L.name=s.names(i)
        out=np.maximum(np.abs(L.c[:,0])-h['length']/2,np.abs(L.c[:,2])-h['width']/2);f=h['id'].split(':')[0]
        if '/' in h['id']:
            z,b=h['id'].split('/');L.mine=np.array([n=='+' or n.startswith(z+'/') and '/'+b+'/' in n+'/' for n in L.name],bool)&(out<=NEAR)
        else:
            L.mine=np.array([n==f or n=='+' or n=='?' and t for n,t in zip(L.name,L.flat&(L.hi[:,1]>1.))],bool)&(out<=NEAR)      # '?': деталь длиннее 60 м, разрезанная при сборке&(L.hi[:,1]>.45)
            L.mine&=~((out>.9)&(L.hi[:,1]<1.2)&(np.maximum(L.e[:,0],L.e[:,2])<1.25))      # скамейки и урны
        L.out=out;return L
    def house(s,h):
        h=dict(h);old='/' in h['id'];s.squash(h);L=s.take(h)
        if old:
            body=s.shell(h,L)
            if body is None:return None
            L=s.take(h)
        else:
            k=np.flatnonzero(L.mine&L.flat&(L.hi[:,1]>max(9,.55*h['floors']*2.8))&(L.lo[:,1]<.6)&(np.abs(L.c[:,2])<.4)&(np.abs(L.e[:,2]*2-h['width'])<.35)&(L.e[:,0]>2))
            if not len(k):s.notes.append(f"тело не найдено {h['id']}");return None
            body=(np.array([L.lo[k,0].min(),L.lo[k,1].min(),L.lo[k,2].min()]),np.array([L.hi[k,0].max(),L.hi[k,1].max(),L.hi[k,2].max()]));L.body=k
        ws=[Wall(a,g,body) for a,g in SIDES]
        dist=bool(np.bincount(s.W.dir[L.i[L.mine]].astype(int),minlength=2).argmax());near=[s.signs[j] for j in np.flatnonzero(np.hypot(s.SX[:,0]-h['x'],s.SX[:,1]-h['z'])<h['length']/2+15)] if len(s.SX) else []
        role,wall=s.roles(h,L,ws,body);look=s.looks.get(h['id'].split(':')[0]) or s.looks.get(h['id'])
        r={**{k:h[k] for k in('id','x','z','yaw','length','width','floors','yard')},'look':look}
        r['sign'],r['about']=signature(h,L,role,wall)
        cells=[] if old else [s.cells(h,L,w,near) for w in ws]
        if look and not old:wall=s.recolor(L,role,wall,look)
        if not old:
            b=L.i[L.body];s.W.R[b,12:15]=lin(wall);s.changed(b)                              # тело было цвета стекла: теперь это стена
        sh,y=s.shafts(h,L,ws,body,near,old);r['y']=y;r['shafts']=sh;r['wall']=wall
        for q in sh:s.entrance(h,L,ws[0 if q['side']>0 else 1],q,y,wall,dist)
        if not old:
            for w,c in zip(ws,cells):s.windows(h,L,w,c,sh,y,wall,dist)
        for q in sh:q.pop('_top',None)
        return r
    def changed(s,b):
        """деталь перекрашена: старая строка снимается, новая добавляется"""
        W=s.W;b=b[b<W.n0]
        if len(b):n=W.add(W.R[b].copy(),W.sh[b],W.c[b],W.lod[b],W.dir[b]);nm=s.names(b);W.dead[b]=True;s.name.update(zip(n.tolist(),nm))
    def squash(s,h):
        """семь рядов окон вместо девяти: всё между y0 и y1 убирается, верх опускается"""
        q=SEVEN.get(h['id'].split(':')[0])
        if not q or q[1]==0:return
        y0,y1=q;W=s.W;d=y1-y0;L=s.take(h);m=np.flatnonzero(L.mine&(L.hi[:,1]>y0+.01));f=lambda v:np.where(v<=y0,v,np.where(v<y1,y0,v-d))
        if not (L.hi[m,1]>25).any():return
        def fix(R,L,m):
            R=R.copy();tall=L.e[m,1]*2>3.5;gone=~tall&(L.c[m,1]>y0)&(L.c[m,1]<y1);a,b=f(L.lo[m,1]),f(L.hi[m,1]);k=np.where(tall,(b-a)/(L.hi[m,1]-L.lo[m,1]),1.)
            R[:,4:7]*=k[:,None];R[:,7]=np.where(tall,(a+b)/2,np.where(L.c[m,1]>=y1,R[:,7]-d,R[:,7]));return R[~gone],~gone
        R,g=fix(W.R[L.i[m]],L,m);i=L.i[m];n=W.add(R,W.sh[i[g]],W.c[i[g]],W.lod[i[g]],W.dir[i[g]]);s.name.update(zip(n.tolist(),L.name[m][g]));W.dead[i]=True;s.stat['сжато деталей']+=len(i)
        i=W.near(h['x'],h['z'],math.hypot(h['length'],h['width'])/2+3,True);S=Local(h,W.S[i],W.ssh[i]);o=np.maximum(np.abs(S.c[:,0])-h['length']/2,np.abs(S.c[:,2])-h['width']/2)
        m=np.flatnonzero((o<=NEAR)&(S.hi[:,1]>y0+.01));R,g=fix(W.S[i[m]],S,m);W.add_solid(R,W.ssh[i[m][g]],W.sdir[i[m][g]]);W.sdead[i[m]]=True
        for e in s.ex.values():
            for c in e.values():
                for key in('signs','lights'):
                    for t in c.get(key,[]):
                        a,_,b=(np.array(t['pos'])-L.o)@L.Q
                        if abs(a)<h['length']/2+2 and abs(b)<h['width']/2+3 and t['pos'][1]>y0 and not t.get('_low'):t['pos'][1]=round(max(y0,t['pos'][1]-d),3);t['_low']=1;s.stat['вывески и лампы ниже']+=1
    # ----- дом старой карты: только стены
    def shell(s,h,L):
        hgt=L.e[:,1]*2;thick=np.minimum(L.e[:,0],L.e[:,2])*2
        k=np.flatnonzero(L.mine&(L.sh==0)&(hgt>7)&(L.name!='+')&(L.lo[:,1]<1.2)&(np.sqrt((L.L**2).sum(1)).min(1)<.45)&(np.sqrt((L.L**2).sum(1)).max(1)>8))
        if not len(k):return None
        size=np.sqrt((L.L**2).sum(1));long=max(k,key=lambda j:max(size[j,0],size[j,2]))
        ax=0 if size[long,0]>size[long,2] else 2;v=L.L[long][:,ax]/size[long,ax];g=L.Q@v;yaw=math.atan2(-g[2],g[0])
        h['x'],h['z']=(float(t) for t in s.W.R[L.i[long]][[3,11]]);h['yaw']=round(yaw,4);W_=float(size[long,ax])
        M=Local(h,s.W.R[L.i[k]],s.W.sh[L.i[k]]);par=[(float(M.c[j,2]),float(M.lo[j,0]),float(M.hi[j,0])) for j in range(len(k)) if M.e[j,2]<1.2 and M.e[j,0]>4 and abs(M.c[j,2])>6 and abs(M.c[j,2])<26 and min(M.hi[j,0],W_/2)-max(M.lo[j,0],-W_/2)>8]
        if not par:                                                               # задней стены нет: ширина по торцу
            par=[(float(M.c[j,2])*2,0,0) for j in range(len(k)) if M.e[j,0]<.6 and 6<M.e[j,2]*2<26 and abs(abs(M.c[j,0])-W_/2)<1.5 and abs(abs(M.c[j,2])-M.e[j,2])<1]
        if not par:s.notes.append(f"нет второй стены {h['id']}");return None
        b=min(par,key=lambda t:abs(t[0]))[0];wid=abs(b)+.3;o=L.o*0+np.array([h['x'],0,h['z']])+np.array([math.sin(yaw),0,math.cos(yaw)])*b/2
        h['x'],h['z'],h['length'],h['width']=round(float(o[0]),2),round(float(o[2]),2),round(W_,2),round(wid,2);top=float(L.hi[long,1])
        return np.array([-W_/2,0.,-wid/2]),np.array([W_/2,top,wid/2])
    # ----- роли
    def roles(s,h,L,ws,body):
        role=np.full(len(L.i),'',object);area=collections.Counter();bodyk=set(getattr(L,'body',[]))
        for w in ws:
            x0,x1,y0,y1,d0,d1=w.span(L);m=L.mine&(role=='')&(d1>.01)&(d1<3.2)&(d0>-1.2)&(np.minimum(x1,w.x1)-np.maximum(x0,w.x0)>.05)&(y0<w.top-.35)
            ww,hh=x1-x0,y1-y0;thin=np.abs(d1-d0)
            door=m&(y0<1.35)&(hh>1.75)&(hh<2.65)&(ww>1.1)&(ww<2.3)&(thin<.3)&~is_col(L.col,GLASS_L)
            role[door]='дверь';m&=~door
            role[m&(d1>FLAT)&(hh<3.5)&(ww>1.)&(hh<ww*3)&(y0>2.3)]='балкон';role[m&(d1>FLAT)&(hh>=3.5)&(ww>1)]='эркер';m&=role==''
            role[m&(hh<2.2)&(ww>2.2*hh)&(ww>.9)]='полоса';role[m&(hh>=2.2)&(ww<9)]='вертикаль'
            for k in np.flatnonzero(m&(d1<=FLAT)):
                c=srgb(L.col[k])
                if c.mean()>140 and ww[k]*hh[k]>.4:area[tuple(int(v) for v in np.round(c))]+=float(min(ww[k],w.x1-w.x0)*hh[k])
        role[L.mine&(L.lo[:,1]>body[1][1]-.7)&(role=='')]='крыша';role[L.mine&(role=='')]='прочее'
        for k in bodyk:role[k]='тело'
        c=srgb(L.col[list(bodyk)]).mean(0) if bodyk else np.zeros(3)
        wall=tuple(int(v) for v in np.round(c)) if c.mean()>140 else area.most_common(1)[0][0] if area else(226,219,203)      # светлое тело само и есть стена
        return role,wall
    def recolor(s,L,role,wall,look):
        wl=lin(wall);mw=np.abs(L.col-wl).max(1)<.012;flat=np.isin(role,('полоса','вертикаль','прочее'))
        for m,c in((mw&(flat|np.isin(role,('балкон','эркер'))),look.get('wall')),(~mw&np.isin(role,('полоса','вертикаль'))&~is_col(L.col,GLASS_L),look.get('trim')),(np.isin(role,('балкон','эркер'))&~is_col(L.col,GLASS_L),look.get('balcony'))):
            i=L.i[m]
            if c and len(i):s.W.R[i,12:15]=lin(c);s.changed(i)
        s.stat['домов перекрашено по фото']+=1;return tuple(look.get('wall') or wall)
    # ----- окна
    def cells(s,h,L,w,signs):
        x0,x1,y0,y1,d0,d1=w.span(L);on=(np.minimum(x1,w.x1)-np.maximum(x0,w.x0)>.02)&(y1>w.y0+.02)&(y0<w.top);body=np.isin(np.arange(len(L.i)),L.body)
        hh=y1-y0;lit=s.W.c[L.i]==s.W.cl.index('neon')
        m=on&(((d1>-.03)&(d0<1.6)&L.mine)|body);bal=m&~body&(d1>FLAT)&(hh<3.5)&~is_col(L.col,GLASS_L);dd=np.where(body,0,d1)
        flat=np.flatnonzero(m&~bal);im=paint(w,L,flat,dd[flat]-.001*body[flat])
        full=np.flatnonzero(on&(((d1>-.03)&(d0<1.6)&(d1<1.7))|body));fl=paint(w,L,full,dd[full]-.001*body[full])
        g=is_col(L.col,GLASS_L);seen=np.where(im>=0,g[im],False);bodyglass=g[L.body].any()
        if not bodyglass:
            dark=seen.mean()
            if dark<.02:seen=np.where(im>=0,body[im],False)                            # светлое тело и ни одного окна: окна в клетках между полосами
        zone=shops(w,L,signs);door=(L.mine&(hh>1.75)&(hh<2.65)&(x1-x0>1.1)&(x1-x0<2.3)&(y0<1.35)&(d1<2)&is_col(L.col,SHOP_L)&(d1>0));zone+=[(x0[k]-2.2,x1[k]+2.2) for k in np.flatnonzero(door)]
        out=[]
        for a,b,c,e in rects(seen):
            k=im[(c+e)//2,(a+b)//2]
            if k<0:continue
            dep=0. if body[k] else float(d1[k])
            r=dict(x0=w.x0+a*RES,x1=w.x0+b*RES,y0=w.y0+c*RES,y1=w.y0+e*RES,d=dep,body=bool(body[k]))
            r['shop']=r['y1']<w.y0+4.9 and any(p<r['x1'] and q>r['x0'] for p,q in zone);out.append(r)
        wing=[(corners(L,k,L.sh[k]),L.lo[k,1],L.hi[k,1]) for k in np.flatnonzero(on&~body&((d1>=1.7)|~L.flat&(d1>.1))&(d0<3)&(L.e.max(1)>.6))]      # соседнее крыло: по плану, а не по виду спереди
        return dict(wing=wing,cells=out,front=fl,flat=im,bal=np.flatnonzero(bal&(d1>.7)&(x1-x0>1.5)&((x1-x0<6.5)|(y0>5.5))),span=(x0,x1,y0,y1,d0,d1),glass=g,body=body)
    def windows(s,h,L,w,C,shafts,y,wall,dist):
        long_=w.x1-w.x0;put=lambda *a,**k:s.out.box(L,w,dist,*a,**k);rowsF=collections.defaultdict(list);x0,x1,y0,y1,d0,d1=C['span']
        stair=[(q['x']-SW/2,q['x']+SW/2,y+q['_top']) for q in shafts if w.ax=='b' and q['side']==w.sg]
        dark=lambda c:(66,84,104)
        for c in C['cells']:
            parts=[(c['x0'],c['x1'])]
            if stair:
                for a,b,t in stair:
                    if c['y0']<(t if c['d']<FLAT else y+PORTAL_H+.1):parts=[p for u,v in parts for p in((u,min(v,a-.05)),(max(u,b+.05),v)) if p[1]-p[0]>.05]
            hgt=c['y1']-c['y0']
            if c['shop']:
                if c['body']:
                    for u,v in parts:put((u+v)/2,(c['y0']+c['y1'])/2,.004,v-u,hgt,.02,dark(c),'stone',0)      # стекло витрины: тело за ним стало стеной
                s.stat['клеток витрин']+=1;continue
            if hgt<.5 or c['x1']-c['x0']<.4:s.stat['узких клеток']+=1;continue
            if c['x1']-c['x0']>.7*long_ and hgt>6:s.stat['глухих стен']+=1;continue
            n=max(1,round(hgt/2.9)) if hgt>2.6 else 1
            for f in range(n):
                a=c['y0']+hgt*f/n;fh=hgt/n;wh=min(WIN_H,fh-.16);yb=a+(fh-wh)/2 if fh-wh<.45 else a+min(SILL,fh-wh-.08)
                if a<w.y0+.35 and yb<w.y0+1.2:yb=min(max(yb,w.y0+1.2),a+fh-wh-.08)
                for u,v in parts:
                    ww=v-u
                    if ww<.4:continue
                    k=max(1,round(ww/STEP)) if ww>WIDE else 1;one=(ww-PIER*(k-1))/k-.14
                    for j in range(k):
                        x=u+.07+one/2+j*(one+.14+PIER);s.window(L,w,C,put,x,yb+wh/2,one,wh,c['d'],wall,rowsF)
                        if j and c['body']:put(x-one/2-.07-PIER/2,(a+a+fh)/2,0,PIER,fh,.13,wall,'stone',1)      # простенок: окна утоплены на 0,12 м
        for (yy,hh,d),xs in rowsF.items():                                       # издали: одна полоса на ряд, окна на ней рисует шейдер
            xs.sort();run=[*xs[0]]
            for a,b in xs[1:]+[(1e9,1e9)]:
                if a-run[1]>4 or any(run[1]<t<a for u,v,_ in stair for t in((u+v)/2,)):      # на глухой стене и на лестнице ряда нет
                    k=math.ceil((run[1]-run[0])/ROW-.01);one=(run[1]-run[0])/k                # кусок ложится в свой кусок карты, как и сами окна
                    for t in range(k):put(run[0]+one*(t+.5),yy,d-.005,one,hh,.02,wall,'glass',FAR)
                    run=[a,b]
                else:run[1]=max(b,run[1])
    def window(s,L,w,C,put,x,y,ww,wh,d,wall,far):
        im=C['front'];j,i=int((y-w.y0)/RES),int((x-w.x0)/RES);k=im[min(max(j,0),im.shape[0]-1),min(max(i,0),im.shape[1]-1)]
        if k>=0 and not C['body'][k] and(not C['glass'][k] or C['span'][5][k]>d+.1):s.stat['закрыто другой деталью']+=1;return
        if C['wing']:
            a,b=sorted((x-ww*.3,x+ww*.3));v=w.vol(a,b,y-.2,y+.2,d+.02,d+.35)
            if any(overlap(q,e,g,*v) for q,e,g in C['wing']):s.stat['закрыто крылом']+=1;return
        if 'ray' not in C:i=np.flatnonzero(~C['body']&(L.e.max(1)>.1));C['ray']=i,L.lo[i],L.hi[i]
        i,lo,hi=C['ray'];v=w.vol(x-ww/2-.1,x+ww/2+.1,y-.1,y+.3,d+.06,d+.62);near=i[((lo<v[1])&(hi>v[0])).all(1)]       # что вообще есть перед этим окном
        for xx in((x,x-ww/2+.4,x+.42) if ww>=1.5 else(x,)) if len(near) else():      # луч наружу от стекла
            for up in(0,.2):
                v=w.vol(xx-.03,xx+.03,y+up-.02,y+up+.02,d+.06,d+.62);q=near[((L.lo[near]<v[1])&(L.hi[near]>v[0])).all(1)]
                if any(L.flat[k] and C['span'][4][k]<d+.38 or not L.flat[k] and overlap(corners(L,k,L.sh[k]),L.lo[k,1],L.hi[k,1],v[0]-.12,v[1]+.12) for k in q if not(up==0 and L.hi[k,1]<y+.15)):s.stat['закрыто крылом']+=1;return
        p=L.o+L.Q@w.at(x,y,d+.1)
        if any(math.hypot(p[0]-t[0],p[2]-t[1])<4 and shapely.contains_xy(t[2],p[0],p[2]) for t in s.placed):s.stat['закрыто крылом']+=1;return      # торец вплотную к соседу, а там шахта
        x0,x1,y0,y1,d0,d1=C['span'];b=C['bal'];b=b[(x0[b]<x)&(x1[b]>x)&(y1[b]>y-wh/2-1.3)&(y1[b]<y+.1)] if d<FLAT else b[:0]
        if len(b) and wh>1.1:                                                     # выход на балкон: дверь слева, окно справа
            t=y+wh/2;dd=d+.27
            if ww>=1.5:s.pane(put,x-ww/2+.4,t-1.0,.72,1.96,dd,1);x,ww=x+.42,ww-.86
            elif ww>=.6:s.pane(put,x,t-1.0,min(ww,.8),1.96,dd,1);s.stat['балконных дверей']+=1;far[round(y,2),round(wh,2),round(d,2)].append((x-ww/2,x+ww/2));return
            s.stat['балконных дверей']+=1
        s.pane(put,x,y,ww,wh,d,1 if ww<.95 else 2 if ww<1.95 else 3)
        if wh>1.1:put(x,y+wh*.22,d+.08,ww,.045,.02,FRAME,'plastic',FINE)
        put(x,y-wh/2-.05,d,ww+.12,.05,.17,WHITE,'stone',FINE);far[round(y,2),round(wh,2),round(d,2)].append((x-ww/2,x+ww/2));s.stat['окон']+=1
    def pane(s,put,x,y,ww,wh,d,n):
        put(x,y,d+.02,ww+.1,wh+.1,.035,FRAME,'plastic',WINDOW);put(x,y,d+.055,ww,wh,.02,PANE,'glass',WINDOW)
        for i in range(1,n):put(x-ww/2+ww*i/n,y,d+.075,.05,wh,.02,FRAME,'plastic',FINE)
    # ----- подъезды
    def ground(s,h,x,b):
        """верх пола под точкой в осях дома; без деталей самого дома"""
        Q=Local(h,np.zeros((0,16)),np.zeros(0,int));p=Q.o+Q.Q@np.array([x,0,b]);i=s.W.near(p[0],p[2],14);R=s.W.R[i];hy=np.abs(R[:,4:7]).sum(1)/2;top=R[:,7]+hy
        wide=np.minimum(np.abs(R[:,0:3]).sum(1),np.abs(R[:,8:11]).sum(1))>1.4;m=(top<np.where(wide,1.35,1.))&(top>-.5)&(R[:,15]>.9);i=i[m];top=top[m];R=R[m]      # терраса у входа бывает 1,2 м
        if not len(i):return 0.,p
        c=R[:,[3,11]];M=np.linalg.pinv(R[:,[0,1,2,4,5,6,8,9,10]].reshape(-1,3,3));q=np.einsum('nij,nj->ni',M,np.column_stack([np.full(len(i),p[0])-c[:,0],np.zeros(len(i)),np.full(len(i),p[2])-c[:,1]]))
        inside=(np.abs(q)<.51).all(1);ex=np.abs(R[:,0:3]).sum(1)/2;ez=np.abs(R[:,8:11]).sum(1)/2;inside&=(np.abs(p[0]-c[:,0])<ex)&(np.abs(p[2]-c[:,1])<ez)
        n=s.names(i[inside]) if inside.any() else [];f=h['id'].split(':')[0];t=[v for v,k,sz in zip(top[inside],n,np.maximum(ex,ez)[inside]) if not((k in(f,'+') or '/' in f and k.startswith(f.split('/')[0]+'/') and '/'+f.split('/')[1]+'/' in k+'/') and sz<4)]
        g=max([0.,*t])
        if shapely.contains_xy(s.walk,p[0],p[2]) and not shapely.contains_xy(s.road,p[0],p[2]):g=max(g,.303)
        return float(g),p
    def blocked(s,h,L,w,x,y,f):
        """что перед дверью мешает: (нельзя, номера мелочи, которую можно снять)"""
        lo,hi=w.vol(x-.7,x+.7,y+.35,y+2.,.02,1.55);Q=L.Q;mid=L.o+Q@((lo+hi)/2);loose=[];bad=0
        for solid in(False,True):
            i=s.W.near(mid[0],mid[2],16,solid);R,sh=(s.W.S,s.W.ssh) if solid else(s.W.R,s.W.sh);D=Local(h,R[i],sh[i]);m=((D.lo<hi-.01)&(D.hi>lo+.01)).all(1)
            for k in np.flatnonzero(m):
                if not D.flat[k] and not overlap(corners(D,k),D.lo[k,1],D.hi[k,1],lo,hi):continue
                wide,thin=sorted((D.e[k,0]*2,D.e[k,2]*2))[::-1];dep=max(w.d(D.lo[k,w.k]),w.d(D.hi[k,w.k]));near=min(w.d(D.lo[k,w.k]),w.d(D.hi[k,w.k]))
                if D.flat[k] and near<.45 and dep<.9 and thin<.6 and D.e[k,1]*2>.5 and(solid or s.names(i[k:k+1])[0] in(f,'+','?')) and not(near>.25 and D.lo[k,1]>y+1.5):continue      # полосы и столбы своей стены; вывеску магазина не режем
                if near<.05 and dep<FLAT+.9 and(solid or s.names(i[k:k+1])[0] in(f,'+','?') or '/' in h['id']):continue                   # отделка самого дома: её вырежет вход
                if wide<3 and D.hi[k,1]<y+3.5 or thin<.6 and wide<14 and D.lo[k,1]<y+1.9 and D.hi[k,1]<y+3.2 or not solid and D.hi[k,1]<y+1.3 and s.names(i[k:k+1])[0]==f:loose.append((solid,i[k]))
                else:bad+=1;s.why[(s.names(i[k:k+1])[0] if not solid else 'столкновение')+' %s у %.1f..%.1f d %.1f..%.1f'%((D.e[k]*2).round(1).tolist(),D.lo[k,1],D.hi[k,1],near,dep)]+=1
        return bad,loose
    def shafts(s,h,L,ws,body,signs,old):
        f=h['id'].split(':')[0];half=(body[1][0]-body[0][0])/2;mid=(body[1][0]+body[0][0])/2;W_=body[1][2]-body[0][2];x0,x1,y0,y1=(None,)*4
        doors=[];shop={1:0,-1:0};gates={}
        for w in ws[:2]:
            x0,x1,y0,y1,d0,d1=w.span(L);hh,ww=y1-y0,x1-x0
            m=L.mine&(y0<1.35)&(hh>1.75)&(hh<2.65)&(ww>1.1)&(ww<2.3)&(np.abs(d1-d0)<.3)&(d1>0)&(d1<1.2)
            if old:m=L.mine&(np.abs(ww-1.9)<.05)&(np.abs(hh-2.5)<.05)&(d1>0)&(d1<.6)
            g=is_col(L.col,SHOP_L)|is_col(L.col,GLASS_L)&(hh>1.95);m&=g|~is_col(L.col,GLASS_L)      # стекло ниже 1,95 м это окно
            shop[w.sg]+=int((m&g).sum()) if not old else 0;gates[w.sg]=[(x0[k]-.25,x1[k]+.25) for k in np.flatnonzero(m&g)] if not old else []
            for k in np.flatnonzero(m&(~g|old)):
                x=(x0[k]+x1[k])/2
                if not any(abs(x-q[0])<1.8 and q[1]==w.sg for q in doors):doors.append((float(x),w.sg))
        yard=h['yard']
        if shop[yard]>shop[-yard]:yard=-yard                                      # сторона с магазинами это улица
        zone={w.sg:shops(w,L,signs) for w in ws[:2]};wing=s.wings.get(h['id']);sure=bool(doors)
        top=body[1][1];want=[]
        if sure:want=[(x,sg,True) for x,sg in doors]
        elif wing:
            u=(np.array([wing[0],0,wing[1]])-L.o)@L.Q;x=mid+math.copysign(half-EDGE-SW/2-1.,u[0]-mid);want=[(x,yard,False)]
        else:
            n=max(1,round((2*half)/EVERY));want=[(body[0][0]+2*half*(i+.5)/n,yard,False) for i in range(n)]
        # высота земли: одна на дом, та, что подходит большинству дверей
        level=lambda sd,d:[round(s.ground(h,x,ws[0 if sg*sd>0 else 1].at(0,0,d)[2])[0]+.08,2) for x,sg,_ in want]
        tries=[y for sd in(1,-1) for d in(1.,1.65) for y,_ in collections.Counter(level(sd,d)).most_common(2)];got=None      # с другой стороны дома земля может быть выше
        for y in dict.fromkeys(tries):
            t=s.place(h,L,ws,body,want,sure,wing,signs,zone,gates,y,old)
            if got is None or len(t[0])>len(got[0]):got=t+(y,)
            if len(got[0])==len(want):break
        out,cnt,notes,y=got;s.stat.update(cnt);s.notes+=notes
        return [{k:q[k] for k in('x','side','mirror','floors','no','_top','_loose','_ground','_door','_from','_sign')} for q in out],y
    def place(s,h,L,ws,body,want,sure,wing,signs,zone,gates,y,old):
        """расставить подъезды, если пол первого этажа на высоте y -> шахты, счётчики, заметки"""
        f=h['id'].split(':')[0];half=(body[1][0]-body[0][0])/2;mid=(body[1][0]+body[0][0])/2;W_=body[1][2]-body[0][2];top=body[1][1];cnt=collections.Counter();notes=[]
        out=[];alien=[];top_=LOW+H*max(2,min(12,int((top-y-LOW-.3)/H+1e-6)))
        for solid in(False,True):
            i=s.W.near(h['x'],h['z'],math.hypot(h['length'],h['width'])/2+3,solid);R,sh=(s.W.S,s.W.ssh) if solid else(s.W.R,s.W.sh);D=Local(h,R[i],sh[i])
            m=(D.hi[:,1]>y+.15)&(np.abs(D.c[:,0])-D.e[:,0]<half+2)&(np.abs(D.c[:,2])-D.e[:,2]<W_/2+2)&(D.e.max(1)>1.5);nm=np.array([t not in(f,'+','?') for t in s.names(i)],bool)&(not old)&(not solid)
            for k in np.flatnonzero(m&~D.flat):alien.append((corners(D,k,sh[i[k]]),D.lo[k,1],D.hi[k,1]))
            for k in np.flatnonzero(m&D.flat&((D.e.min(1)>2)|nm)):
                if nm[k] or np.abs(D.c[k,2])>1 or np.abs(D.c[k,0])-D.e[k,0]>half-.5:alien.append((corners(D,k),D.lo[k,1],D.hi[k,1]))      # тело соседнего дома
        def test(x,sg,mirror):
            w=ws[0 if sg>0 else 1];c=x-sg*(DOOR_OFF if mirror else -DOOR_OFF)      # середина шахты: дверь в x + side*(±0,61)
            if c-SW/2<body[0][0]+.3 or c+SW/2>body[1][0]-.3:return 'у торца',None
            if not sure and not wing and(c-SW/2<body[0][0]+EDGE-.01 or c+SW/2>body[1][0]-EDGE+.01) and 2*half>2*EDGE+SW+1:return 'у торца',None
            if W_<SD+.3:return 'дом узкий',None
            for q in out:
                if abs(q['x']-c)<SW+.4 and(q['side']==sg or W_<2*SD+.3):return 'рядом шахта',None
            if any(a<x+.7 and b>x-.7 for a,b in(gates[sg] if sure else zone[sg]+gates[sg])):return 'витрина',None      # у настоящей двери Умара вывеска рядом не мешает
            g,p=s.ground(h,x,w.at(0,0,1.)[2]);g2=s.ground(h,x,w.at(0,0,1.65)[2])[0]
            if max(abs(y-g),abs(y-g2))>.2+1e-6 or max(g,g2)>y+.1:return 'земля на другой высоте',None
            far=L.o+L.Q@w.at(x,0,1.7)
            if shapely.contains_xy(s.road,[p[0],far[0]],[p[2],far[2]]).any():return 'дорога',None
            bad,loose=s.blocked(h,L,w,x,y,f)
            if bad:return 'занято',None
            # чужое или косое в шахте и у входа (соседнее крыло, башня, навес): это не разрежем
            for v in(w.vol(c-SW/2,c+SW/2,y,y+top_,-SD,-FRONT),w.vol(min(c-SW/2,x-1.1),max(c+SW/2,x+1.1),y,y+3.,-FRONT,1.55)):
                for q,a,b in alien:
                    if overlap(q,a,b,*v):return 'чужое крыло',None
            for o in s.others:
                if o['id']!=h['id'] and math.dist((o['x'],o['z']),(h['x'],h['z']))<(o['length']+h['length'])/2+15 and not old:
                    d=np.array([p[0]-o['x'],p[2]-o['z']]);a,b=d@(math.cos(o['yaw']),-math.sin(o['yaw'])),d@(math.sin(o['yaw']),math.cos(o['yaw']))
                    if abs(a)<o['length']/2+.3 and abs(b)<o['width']/2+.3:return 'соседний дом',None
            return '',dict(x=round(float(c),2),side=int(sg),mirror=bool(mirror),_loose=loose,_ground=g,_door=float(x),_from=None,_sign=[(a,b) for a,b in shops(w,L,signs,.1)])
        for x,sg,_ in want:
            why=collections.Counter();s.why=collections.Counter();got=None
            for side in(sg,-sg):
                for dx in sorted(np.arange(-SHIFT,SHIFT+.01,.5),key=abs):
                    m0=(x-mid)*side>0
                    for mir in(m0,not m0):
                        t,q=test(x+dx,side,mir)
                        if q:got=q;break
                        why[t]+=1
                    if got:break
                if got:break
            if not got:cnt['подъезд не встал']+=1;notes.append(f"подъезд не встал {h['id']} x {x:.1f} сторона {sg}: {dict(why.most_common(3))} {s.why.most_common(3)}");continue
            if got['side']!=sg:cnt['подъезд на другой стороне']+=1
            elif abs(got['_door']-x)>.1:cnt['подъезд сдвинут']+=1
            got['_from']=(x,sg) if sure else None;fl=int((top-y-LOW-.3)/H+1e-6);got['floors']=max(2,min(fl,12));got['_top']=LOW+H*got['floors']+.2;out.append(got)
        out.sort(key=lambda q:(-q['side'],q['x']*q['side']))
        for n,q in enumerate(out):q['no']=n+1
        return out,cnt,notes
    def old_door(s,h,was):
        """дверь Умара с её козырьком и ступенями: на этом месте или рядом теперь настоящий вход"""
        if not was:return
        L=s.take(h);x,sg=was;half=h['width']/2;d1=sg*L.c[:,2]+L.e[:,2]-half;d0=d1-2*L.e[:,2];ww,hh=2*L.e[:,0],2*L.e[:,1];own=L.mine|(np.isin(L.name,(h['id'].split(':')[0],'+'))&(L.hi[:,1]>.1)&(L.e.max(1)<2.1));m=own&(np.abs(L.c[:,0]-x)<.7)&(d1>0)&(d0>-.4)&(d0<1.8)
        door=(L.lo[:,1]<1.35)&(hh>1.75)&(hh<2.65)&(ww>1.1)&(ww<2.3)&(2*L.e[:,2]<.3);roof=(hh<.6)&(d1>.7)&(L.lo[:,1]>1.9)&(L.lo[:,1]<3.7)&(ww>1.2)&(ww<4.6);step=(L.hi[:,1]<1.3)&(ww>1.)&(ww<4.)&(d1>.25)
        k=L.i[m&(door|roof|step)];s.W.dead[k]=True;s.stat['снято у старой двери']+=len(k)
        i=s.W.near(h['x'],h['z'],math.hypot(h['length'],h['width'])/2+3,True);D=Local(h,s.W.S[i],s.W.ssh[i]);c=L.c[m&(door|roof|step)]
        if len(k) and len(i):t=cKDTree(D.c).query(c,distance_upper_bound=.03);s.W.sdead[i[t[1][t[0]<.03]]]=True
    def old_windows(s,h,L,w,q,y,wall,dist):
        """дом старой карты: обычные окна в столбе лестницы закладываются стеной, там будут окна лестницы"""
        M=s.take(h);a0,a1,b0,b1,d0,d1=w.span(M);x=q['x'];ww,hh=a1-a0,b1-b0
        m=M.flat&M.mine&(d1>-.35)&(d0>-.35)&(d1<.5)&(ww<2.6)&(hh<2.3)&(b0>y+2.4)&(b1<y+q['_top']+1.)&(a1>x-.8)&(a0<x+.8)
        big=np.flatnonzero(m&(ww>.6)&(hh>.8))
        if not len(big):return
        box=[]
        for k in big:                                                            # окно целиком: рама, стекло, переплёт, отлив
            if not any(a0[k]>=a-.05 and a1[k]<=b+.05 and b0[k]>=c-.05 and b1[k]<=e+.05 for a,b,c,e in box):box.append((a0[k],a1[k],b0[k],b1[k]))
        for a,b,c,e in box:
            g=M.mine&M.flat&(d1>-.4)&(d1<.5)&(a0>a-.35)&(a1<b+.35)&(b0>c-.35)&(b1<e+.35);s.W.dead[M.i[g]]=True
            s.out.box(L,w,dist,(a+b)/2,(c+e)/2,-.145,b-a+.02,e-c+.02,.15,wall,'stone',1);s.hole.append(len(s.out.R)-1);s.stat['окон заложено']+=1
    def entrance(s,h,L,w,q,y,wall,dist):
        W=s.W;f=h['id'].split(':')[0];x,dx,top=q['x'],q.pop('_door'),q['_top'];old='/' in h['id'];s.old_door(h,q.pop('_from'));
        if old:s.old_windows(h,L,w,q,y,wall,dist)
        put=lambda *a,**k:s.out.box(L,w,dist,*a,**k)
        for solid,k in q.pop('_loose'):(W.sdead if solid else W.dead)[k]=True;s.stat['снято перед дверью']+=1
        def ours(i,D):
            n=s.names(i);return np.array([a in(f,'+','?') or '/' in h['id'] for a in n])|(D.e.max(1)<1.5)
        body=lambda i,D:np.ones(len(i),bool)
        vols=[w.vol(x-SW/2,x+SW/2,y,y+top,-SD,-FRONT),w.vol(dx-DOOR_W/2,dx+DOOR_W/2,y,y+DOOR_H,-FRONT-.05,1.55),w.vol(min(x-SW/2,dx-.95),max(x+SW/2,dx+.95),y-.02,y+PORTAL_H,.0,1.55)]
        blind=[];wins=[];M=s.take(h);lo,hi=vols[0];t=[(L.o+L.Q@np.array([a,0,b]))[[0,2]] for a,b in((lo[0],lo[2]),(hi[0],lo[2]),(hi[0],hi[2]),(lo[0],hi[2]))];s.placed.append((*np.mean(t,0),shapely.Polygon(t),hi[1]))
        a0,a1,b0,b1,d0,d1=w.span(M)
        for k in range(q['floors']-1):
            v0=y+LOW+H*k+SWIN_Y;v1=v0+SWIN_H
            m=(a0<x+SWIN_W/2)&(a1>x-SWIN_W/2)&(b0<v1)&(b1>v0)&(d1>FLAT-.05)&(d0<1.6)
            if m.any() or v1>w.top-.5 or any(a<x+SWIN_W/2 and b>x-SWIN_W/2 and v0<4.8 for a,b in q['_sign']):blind.append(k)
            else:wins.append((v0,v1));vols.append(w.vol(x-SWIN_W/2,x+SWIN_W/2,v0,v1,-FRONT-.05,FLAT))
        for v in vols:
            for solid in(False,True):
                left=cut(W,h,v,body if solid else ours,solid)
                if len(left):s.stat['не вырезано из шахты или входа']+=len(left);s.notes.append(f"не вырезано {h['id']} подъезд {q['no']}: {[str(t) for t in(s.names(left) if not solid else ['столкновение'])][:4]}")
        for n in s.hole:                                                         # закладка окна тоже с проёмом под окно лестницы
            R=np.array([s.out.R[n]]);D=Local(h,R,np.zeros(1,int));a,b=D.lo[0],D.hi[0];P_=[(a,b)]
            for v0,v1 in wins:P_=[t for a,b in P_ for t in(minus(a,b,*w.vol(x-SWIN_W/2,x+SWIN_W/2,v0,v1,-.5,FLAT)) if w.x0<x and a[1]<v1 and b[1]>v0 and a[w.j]<x+SWIN_W/2 and b[w.j]>x-SWIN_W/2 else [(a,b)])]
            for k,(a,b) in enumerate(P_):
                t=rows(D.Q,D.o,(a+b)/2,b-a,R[0,12:15],1.)
                if k:s.out.R.append(t);s.out.G.append(s.out.G[n])
                else:s.out.R[n]=t
        s.hole=[]
        for v0,v1 in wins:                                                       # окно лестницы: рама и стекло в глубине проёма
            yy=(v0+v1)/2;put(x,yy,-.10,SWIN_W,SWIN_H,.02,(150,185,205),'glass',1)
            for t in(-SWIN_W/2+.03,0,SWIN_W/2-.03):put(x+t,yy,-.08,.06,SWIN_H,.03,FRAME,'plastic',1)
            for t in(v0+.03,v1-.03):put(x,t,-.08,SWIN_W,.06,.03,FRAME,'plastic',1)
            s.stat['окон лестниц']+=1
        put(dx,y+CANOPY_Y+.07,0,2.0,.14,1.25,WHITE,'stone',0,True)                 # козырёк
        for e in(-1,1):put(dx+e*(DOOR_W/2+.05),y+DOOR_H/2,0,.1,DOOR_H,.05,GREY,'stone',1)      # обрамление проёма
        put(dx,y+DOOR_H+.04,0,DOOR_W+.2,.08,.05,GREY,'stone',1)
        g=q['_ground'];put(dx,(g-.1+y-.01)/2,-.02,1.9,y-.01-g+.1,1.1,GREY,'stone',1,True)      # площадка у двери
        if y-g>.12:put(dx,(g-.1+(g+y)/2)/2,1.08,1.9,(g+y)/2-g+.1,.35,GREY,'stone',1,True)
        if blind:q['blind']=blind
        q.pop('_ground');q.pop('_sign');c=L.o+L.Q@w.at(dx,0,.05);n=L.Q@w.n;t=np.cross([0,1,0],n);s.ways.append(shapely.Polygon([(c+t*a+n*b)[[0,2]] for a,b in((-.9,0),(.9,0),(.9,3),(-.9,3))]))

def signature(h,L,role,wall):
    """вид дома без размеров до сантиметра: дома с одной подписью собраны из одинаковых деталей"""
    n=collections.Counter(role[L.mine]);top=lambda r,k=2:[c for c,_ in collections.Counter('%02x%02x%02x'%tuple(int(v) for v in np.round(srgb(c))) for c in L.col[L.mine&(role==r)]).most_common(k)]
    ab=dict(этажи=h['floors'],длина=round(h['length']),ширина=round(h['width']),стена='%02x%02x%02x'%tuple(wall),полосы=(n['полоса'],top('полоса')),вертикали=(n['вертикаль'],top('вертикаль')),балконы=(n['балкон']+n['эркер'],top('балкон',1)+top('эркер',1)),крыша=(n['крыша'],top('крыша',1)))
    return '%08x'%zlib.crc32(json.dumps(ab,sort_keys=True,ensure_ascii=False).encode()),ab

# ===== запись =====
class Keep:
    """что было до нас: повторный запуск начинает с того же места"""
    def __init__(s,DST):s.DST=DST;s.D=DST/'tools/port/streets_lib/cache/own_before';s.J=s.D/'after.json'
    def sha(s,f):return hashlib.sha1(f.read_bytes()).hexdigest()
    def restore(s):
        if not s.J.exists():return
        J=json.load(open(s.J,encoding='utf-8'));n=0;same={r for r,q in J.items() if(s.DST/r).exists() and s.sha(s.DST/r)==q['after']}
        m=[r in same for r in J if r.endswith('.nvm')]
        if any(m) and not all(m):raise SystemExit('СТОП: после own_houses.py карту меняли другие шаги, одним этим шагом её не обновить. Запусти build_streets.py')
        for r,q in J.items():
            f=s.DST/r
            if r not in same:continue                                             # карту собрали заново: это уже не наш файл
            if q['new']:f.unlink()
            else:shutil.copy2(s.D/r,f)
            n+=1
        print('возвращено своих прошлых правок:',n);shutil.rmtree(s.D)
    def save(s,rel,data):
        f=s.DST/rel;new=not f.exists()
        if not new:(s.D/rel).parent.mkdir(parents=True,exist_ok=True);shutil.copy2(f,s.D/rel)
        f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(data);s.log[rel]={'after':hashlib.sha1(data).hexdigest(),'new':new}
    def write(s,W,out,A,ex,B,cells,table,none):
        s.log={};s.D.mkdir(parents=True,exist_ok=True);dump=lambda d:json.dumps(d,ensure_ascii=False,separators=(',',':')).encode()
        # детали: снятые старые строки и новые
        n=np.arange(W.n0,len(W.R));n=n[~W.dead[n]];R=np.concatenate([W.R[n],np.array(out.R).reshape(-1,16)]);G=np.array(out.G,int).reshape(-1,4)
        G=np.concatenate([np.column_stack([W.sh[n],W.c[n],W.lod[n],W.dir[n]]).astype(int).reshape(-1,4),G])
        m=np.arange(W.m0,len(W.S));m=m[~W.sdead[m]];T=W.S[m].copy();size=np.sqrt(np.stack([(T[:,[k,k+4,k+8]]**2).sum(1) for k in range(3)],1));T[:,[0,4,8]]/=size[:,[0]];T[:,[1,5,9]]/=size[:,[1]];T[:,[2,6,10]]/=size[:,[2]];T[:,12:15]=size;T[:,15]=W.ssh[m]
        T=np.concatenate([T,np.array(out.S).reshape(-1,16)]);TD=np.r_[W.sdir[m],np.array(out.SG,bool)].astype(int)
        def chunk(R,size):k=np.floor(R[:,[3,11]]/CHUNK).astype(int);k[size>BIG+.01]=9999;return k
        ck=chunk(R,np.sqrt(np.stack([(R[:,[k,k+4,k+8]]**2).sum(1) for k in range(3)],1)).max(1));tk=chunk(T,T[:,12:15].max(1))
        name=lambda k:'big' if k[0]==9999 else '%d_%d'%tuple(k)
        add=collections.defaultdict(list);sol=collections.defaultdict(list)
        key=np.column_stack([G[:,3],ck,G[:,:3]]);o=np.lexsort(key.T[::-1]);key=key[o]
        for p in(np.split(o,np.flatnonzero(np.any(key[1:]!=key[:-1],1))+1) if len(o) else []):add[int(G[p[0],3]),name(ck[p[0]])].append((tuple(int(v) for v in G[p[0],:3]),R[p]))
        for i in range(len(T)):sol[int(TD[i]),name(tk[i])].append(T[i])
        gone=collections.defaultdict(lambda:collections.defaultdict(list));sgone=collections.defaultdict(list)
        for i in np.flatnonzero(W.dead[:W.n0]&~W.hid):
            if i<len(W.K):gone[W.K[i,0]][W.K[i,1]].append(W.K[i,5])
        for i in np.flatnonzero(W.sdead[:W.m0]&~W.shid):sgone[W.SK[i,0]].append(W.SK[i,1])
        ids={(int(d=='districts'),n):k for k,(d,n) in enumerate(W.names)};todo=set(add)|set(sol)|{(int(W.names[k][0]=='districts'),W.names[k][1]) for k in(*gone,*sgone)};fresh=collections.defaultdict(list)
        for d,nm in sorted(todo):
            rel=f"assets/{'districts' if d else 'map'}/{nm}.nvm";f=s.DST/rel;k=ids.get((d,nm));body=bytearray();g2=0;S=np.zeros((0,16),'<f4')
            if k is not None:
                b=f.read_bytes();g,ns=struct.unpack_from('<2I',b,4);at=12
                for j in range(g):
                    hd=struct.unpack_from('<4I',b,at);r=np.frombuffer(b,'<f4',hd[3]*16,at+16).reshape(-1,16);at+=16+hd[3]*64;x=gone[k].get(j) if k in gone else None
                    if x:r=np.delete(r,x,0)
                    if len(r):body+=struct.pack('<4I',*hd[:3],len(r))+r.tobytes();g2+=1
                S=np.frombuffer(b,'<f4',ns*16,at).reshape(-1,16)
                if k in sgone:S=np.delete(S,sgone[k],0)
            else:fresh[d].append(nm)
            for hd,r in add.get((d,nm),[]):r=r.copy();r[:,[3,7,11]]-=org(nm);body+=struct.pack('<4I',*hd,len(r))+r.astype('<f4').tobytes();g2+=1
            if(d,nm) in sol:r=np.array(sol[d,nm]);r[:,[3,7,11]]-=org(nm);S=np.concatenate([S,r.astype('<f4')])
            s.save(rel,b'NVM1'+struct.pack('<2I',g2,len(S))+bytes(body)+S.astype('<f4').tobytes())
        for d,v in fresh.items():
            rel=f"assets/{'districts' if d else 'map'}/index.json";ix=json.load(open(s.DST/rel));ix['chunks'].update({n:1 for n in v});s.save(rel,json.dumps(ix).encode())
        for d,e in ex.items():
            low=False
            for c in e.values():
                for k in('signs','lights'):
                    for t in c.get(k,[]):low|=bool(t.pop('_low',0))
            if low:s.save(f'assets/{d}/extra.json',json.dumps(e,ensure_ascii=False).encode())
        # деревья и предметы жителей у новых дверей
        z=shapely.union_all(B.ways).buffer(1.);shapely.prepare(z);f=A/'map/green.json';D=json.load(open(f,encoding='utf-8'));n=0
        for c in D['chunks'].values():k=[t for t in c['t'] if not shapely.contains_xy(z,t[1],t[3])];n+=len(c['t'])-len(k);c['t']=k
        if n:s.save('assets/map/green.json',dump(D))
        f=A/'data/district_life.json';q=0
        if f.exists():
            D=json.load(open(f,encoding='utf-8'));k=[o for o in D['objects'] if o.get('at') or not shapely.contains_xy(z,o['p'][0],o['p'][2])];q=len(D['objects'])-len(k);D['objects']=k
            if q:s.save('assets/data/district_life.json',dump(D))
        print('деревьев от дверей убрано',n,'предметов',q,'кусков карты изменено',len(todo))
        D=json.load(open(A/'blocks/places.json',encoding='utf-8'));T={r['id']:r for r in table};C=collections.defaultdict(list)
        for v in D['cells'].values():
            for r in v:
                if r[1]=='U':
                    if r[0] not in T:continue
                    t=T[r[0]];side=t['shafts'][0]['side'] if t['shafts'] else t['yard'];r=[r[0],'U',t['x'],t['y'],t['z'],t['yaw'],t['length'],t['width'],t['floors'],max(1,len(t['shafts'])),side,*(int(v) for v in t['wall']),r[14],0]
                C['%d_%d'%(math.floor(r[2]/CELL),math.floor(r[4]/CELL))].append(r)
        D['cells']=C;s.save('assets/blocks/places.json',dump(D));s.save('assets/blocks/own.json',dump({'cell':CELL,'cells':cells}));json.dump(s.log,open(s.J,'w',encoding='utf-8'))

def write_md(table,none,looks):
    groups=collections.defaultdict(list)
    for r in table:groups[r['sign']].append(r['id'])
    t=['# Высокие дома: какие одинаковые, какие разные','','Пишет `tools/port/own_houses.py`. Подпись считается из деталей дома: этажи, длина, ширина, цвет стены, сколько полос, вертикалей, балконов, крыша.','','| Дом | Место x, z | Этажи | Длина, м | Подъезды | Подпись | Такой же, как | Фото |','| --- | --- | --- | --- | --- | --- | --- | --- |']
    for r in table:
        same=[i for i in groups[r['sign']] if i!=r['id']];k=looks.get(r['id'].split(':')[0]) or looks.get(r['id'])
        t.append(f"| `{r['id']}` | {r['x']:.0f}, {r['z']:.0f} | {r['floors']} | {r['length']:.1f} | {len(r['shafts'])} | {r['sign']} | {', '.join(same) or 'нет'} | {k['source']+' ('+k['date']+')' if k else 'нет'} |")
    big=max(groups.values(),key=len);t+=['',f'Домов: {len(table)}. Разных подписей: {len(groups)}. Самая большая группа одинаковых: {len(big)} ({", ".join(big)}).','',f'Пропущены (дома старой карты без ровной стены или на этом месте стоит другой дом Умара): {", ".join(none) or "таких нет"}.','','Фото «нет»: вид остаётся как у Умара, он делал дома по картам и спутнику.']
    (ROOT/'docs/plan21/HOUSES.md').write_text('\n'.join(t)+'\n',encoding='utf-8')

if __name__=='__main__':main()
