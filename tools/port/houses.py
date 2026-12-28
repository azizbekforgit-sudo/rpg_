#!/usr/bin/env python3
"""Жилые дома старой карты (папки Bldg_*) в нынешнем виде Навои. Дома друга (inbox) не трогает: берёт только детали, чьё имя начинается с Bldg_.
Стены, крыша и место дома остаются, меняется всё на стенах: окна, эркеры, балконы, входы, карнизы, свет.
  python tools/port/houses.py <папка проекта>"""
import sys,json
for _s in (sys.stdout,sys.stderr):_s.reconfigure(encoding="utf-8",errors="replace")
import json,math,struct,pathlib,collections,zlib,time,re
import numpy as np,shapely
from shapely import Polygon,Point
from shapely.ops import unary_union
sys.path.insert(0,str(pathlib.Path(__file__).parent))
from streets import *
from raster import City,load,srgb
from blocks import replaced
from scipy.spatial import cKDTree
DST=pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else ROOT;t0=time.time()
P,cl=load();ct=City(P,cl);own=np.load(ROOT/'tools/port/streets_lib/cache/own.npy',allow_pickle=True);CI={n:i for i,n in enumerate(cl)}
rnd=lambda *a:zlib.crc32(repr(a).encode())/4294967296
def lin(c):c=np.asarray(c,float)/255;return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
STONE,CREAM,SAND=(226,219,203),(233,226,208),(214,200,176)                    # светлый камень фасадов
BRICK=(118,64,46);BROWN=(96,72,58);GRAPH=(72,75,80);WHITE=(238,237,232);TERRA=(206,104,62);GREY=(168,170,170);GLASS=(46,66,92);FRAME_D=(70,50,40);FRAME_W=(240,240,238);LED=(255,176,84);PLINTH=(122,112,102)
import pickle;ROADN=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'))['road'];shapely.prepare(ROADN)
rows=collections.defaultdict(list);solids=collections.defaultdict(list);new=0
def emit(c,R,size,rgb,kind='stone',lod=1,shape=0,solid=False):
    global new
    B=R*np.asarray(size,float)[None,:];half=np.abs(B[1]).sum()/2
    if c[1]+half>.5 and c[1]-half<1.5 and shapely.contains_xy(ROADN,c[0],c[2]):return    # на полотне отделку не ставим
    k=(math.floor(c[0]/64),math.floor(c[2]/64));q=np.array([c[0]-k[0]*64,c[1],c[2]-k[1]*64])
    rows[k,shape,CI[kind],lod].append(np.r_[np.column_stack([B,q]).ravel(),lin(rgb),1.]);new+=1
    if solid:solids[k].append(np.r_[np.column_stack([R,q]).ravel(),size,shape])
class Wall:
    """стена: x вдоль, y вверх от земли, z наружу от лица стены"""
    def __init__(s,c,u,n,W,H,y0):s.c,s.u,s.n,s.W,s.H,s.y0=c,u,n,W,H,y0;s.R=np.column_stack([u,[0,1,0],n]);s.id=(round(c[0]),round(c[2]),round(math.degrees(math.atan2(n[2],n[0]))))
    def box(s,x,y,z,w,h,d,rgb,kind='stone',lod=1,solid=False,turn=0.):
        """x, y середина; z от лица стены до ближней грани"""
        p=s.c+s.u*x+s.n*(z+d/2);R=s.R
        if turn:a=math.radians(turn);R=s.R@np.array([[math.cos(a),-math.sin(a),0],[math.sin(a),math.cos(a),0],[0,0,1]])
        emit(np.array([p[0],s.y0+y,p[2]]),R,(w,h,d),rgb,kind,lod,0,solid)
    def window(s,x,y,w,h,z=0.,frame=FRAME_D,panes=2,sill=WHITE,far=False):
        L=0 if far else 1
        s.box(x,y,z,w+.16,h+.16,.05,frame,'plastic',L)                          # рама
        pw=(w-.06*(panes-1))/panes
        for i in range(panes):s.box(x-w/2+pw/2+i*(pw+.06),y,z+.035,pw,h,.03,GLASS,'glass',L)
        s.box(x,y-h/2-.12,z,w+.34,.09,.20,sill,'stone',2);s.box(x,y+h/2+.16,z,w+.3,.14,.10,sill,'stone',2)
    def ac(s,x,y,z=0.):s.box(x,y,z+.02,.82,.56,.30,(232,232,228),'plastic',2);s.box(x+.12,y,z+.32,.44,.44,.02,(60,62,66),'plastic',2)
    def balcony(s,x,y,w,style,z=0.):
        s.box(x,y,z,w,.14,1.15,WHITE,'stone',1,True)
        if style==0:                                                            # ажурные перила
            for e in(.98,.12):s.box(x,y+e,z+1.08,w,.05,.05,(40,38,38),'metal',1)
            for i in range(int(w/.32)):s.box(x-w/2+.16+i*.32,y+.55,z+1.09,.03,.82,.03,(40,38,38),'metal',2)
        elif style==1:s.box(x,y+.58,z+1.06,w,.96,.06,GRAPH,'plastic',1)          # глухой щит
        else:                                                                   # застеклённая лоджия
            s.box(x,y+.56,z+1.03,w,.98,.10,SAND,'stone',1);s.box(x,y+1.85,z+1.05,w-.1,1.5,.05,GLASS,'glass',1)
            for i in range(5):s.box(x-w/2+.06+i*(w-.12)/4,y+1.85,z+1.04,.07,1.55,.09,FRAME_W,'plastic',1)
            s.box(x,y+2.68,z,w+.1,.12,1.22,WHITE,'stone',1)
            for e in(-1,1):s.box(x+e*(w/2-.05),y+1.35,z,.1,2.6,1.08,SAND,'stone',1)
    def girih(s,x,y0,h,w,rgb,back):
        """панно с узбекским орнаментом: восьмиконечные звёзды и ромбы"""
        s.box(x,y0+h/2,0,w+.3,h+.3,.05,back,'stone',1);n=max(1,int(h/w));st=h/n
        for i in range(n):
            y=y0+st*(i+.5);a=min(w,st)*.52
            for t in(0,45):s.box(x,y,.05,a,a,.05+.012*(t>0),rgb,'plastic',1,turn=t)
            for t in(0,45):s.box(x,y,.10+.012*(t>0),a*.62,a*.62,.04,back,'stone',2,turn=t)
            s.box(x,y,.16,a*.26,a*.26,.03,rgb,'plastic',2,turn=45)
            for e in(-1,1):s.box(x+e*w*.36,y+st/2,.05,a*.28,a*.28,.04,rgb,'plastic',2,turn=45)
def entrance(w,x,style):
    w.box(x,1.25,0,1.9,2.5,.10,FRAME_D if style==0 else GRAPH,'metal',1);w.box(x-.42,1.35,.09,.66,1.7,.03,GLASS,'glass',1);w.box(x+.42,1.35,.09,.66,1.7,.03,GLASS,'glass',1)
    w.box(x,2.95,0,3.2,.18,1.9,WHITE,'stone',1,True);w.box(x,2.80,1.70,3.0,.05,.05,LED,'neon',2);w.box(x,.10,0,3.0,.20,1.7,GREY,'stone',1,True)
    for e in(-1,1):w.box(x+e*1.4,1.45,1.62,.16,2.9,.16,WHITE,'stone',1)
def tall(w,floors,style,long,door):
    fh=(w.H-.4)/floors;far=w.H>12
    if w.W<2.2:return
    n=max(1,int((w.W-1.2)/3.3));step=(w.W-1.2)/n;xs=[-w.W/2+.6+step*(i+.5) for i in range(n)];seed=w.id[:2]
    w.box(0,.5,0,w.W+.1,1.0,.10,PLINTH,'stone',0)
    # что стоит в каждой оси: e эркер, b балкон, l лоджия, w окно, o орнамент
    if n<=2:ax=['w']*n
    elif not long and n<=6:ax=['w']*n;ax[n//2]='o' if style==0 or n%2 else 'w'
    else:ax=[('webwwbew' if style==0 else 'wlwblw')[i%(8 if style==0 else 6)] for i in range(n)];ax=ax if rnd(seed,'m')<.5 else ax[::-1]
    accent=BRICK if style==0 else (TERRA if rnd(seed,'c')<.6 else (150,160,110) if rnd(seed,'c')<.8 else (70,112,130))
    doors={i for i in range(3,n,6)} if door and long else set()
    for i,(x,a) in enumerate(zip(xs,ax)):
        if a=='o':w.girih(x,3.4,w.H-5.2,min(2.4,step*.8),(44,112,140) if rnd(seed,'g')<.6 else TERRA,WHITE);continue
        if a=='e':w.box(x,(w.H+2.9)/2-.3,0,step*.94,w.H-3.5,.62,accent,'stone',0,True);w.box(x,2.86,0,step*.98,.16,.70,WHITE,'stone',1)
        if style==1 and a=='w' and i%3==0:w.box(x,w.H/2+.4,0,step*.92,w.H-1.4,.04,accent if i%2 else GRAPH,'stone',0)
        for f in range(floors):
            y=.4+fh*f+fh*.55
            if f==0 and i in doors:entrance(w,x,style);continue
            if a in'bl' and f:
                w.window(x,y+.02,1.7,1.6,0,FRAME_D if style==0 else FRAME_W,3,far=far);w.balcony(x,.4+fh*f+.02,min(3.1,step*.95),2 if a=='l' else (0 if style==0 else 1))
            elif a=='e' and f:
                for e in(-.5,.5):w.window(x+e*step*.44,y,step*.36,1.65,.62,FRAME_D,1,STONE,far)
                w.box(x,.4+fh*f+.1,.62,step*.94,.2,.05,STONE,'stone',1)
            else:w.window(x,y,1.5 if a!='w' or i%2 else 1.25,1.55,.04 if style==1 else 0,FRAME_D if style==0 else GRAPH,2,far=far)
            if f and a in'we' and rnd(seed,i,f,'ac')<.2:w.ac(x+step*.36,y-1.0,.62 if a=='e' else .04)
    for f in range(1,floors):
        if style==0 and f in(1,floors-1):w.box(0,.4+fh*f,0,w.W+.16,.20,.14,WHITE,'stone',1)
    if style==0:                                                                # рустовка на углах
        for e in(-1,1):
            for k in range(int((w.H-1.2)/.62)):w.box(e*(w.W/2-.28 -.05*(k%2)),1.3+k*.62,0,.56+.1*(k%2),.50,.09,WHITE,'stone',2)
    w.box(0,w.H+.02,-.1,w.W+.9,.32,.75,WHITE,'stone',0);w.box(0,w.H-.32,0,w.W+.4,.30,.34,WHITE if style==0 else GRAPH,'stone',0)
    w.box(0,w.H-.06,.655,w.W+.92,.20,.04,LED,'neon',0)                              # тёплая линия под карнизом: так подсвечены дома в 2026
    if style==0 and long:
        for e in(-1,1):w.box(e*(w.W/2-.66),w.H/2+.4,.02,.13,w.H-1.6,.11,LED,'neon',0)
def low(w,front,seed,col):
    """одноэтажный дом махалли: цоколь, окна в белых обрамлениях, пояс-карниз, айван и ворота"""
    trim=WHITE;acc=[(44,112,140),(142,72,46),(60,120,88),(176,140,72)][int(rnd(seed,'a')*4)]
    w.box(0,.32,0,w.W+.08,.64,.08,(134,92,70),'stone',0);w.box(0,w.H-.22,0,w.W+.2,.24,.16,trim,'stone',0);w.box(0,w.H-.46,0,w.W+.06,.12,.07,acc,'plastic',1)
    for i in range(int(w.W/.9)):w.box(-w.W/2+.45+i*.9,w.H-.62,0,.2,.2,.05,trim,'stone',2,turn=45)
    for e in(-1,1):w.box(e*(w.W/2-.2),w.H/2,0,.42,w.H-.5,.08,trim,'stone',1)
    n=max(1,int((w.W-1.4)/3.0));xs=[(i-(n-1)/2)*(w.W-1.6)/n for i in range(n)];y=1.85
    ay=front and w.W>7 and not ROADN.intersects(Polygon([(w.c+w.u*a+w.n*b)[[0,2]] for a,b in((-3.6,0),(3.6,0),(3.6,3),(-3.6,3))]))
    for i,x in enumerate(xs):
        if ay and i==n//2:
            w.box(x,1.25,0,1.25,2.35,.10,(104,64,38),'wood',1)
            for q in range(2):
                for k in range(3):w.box(x-.3+q*.6,.55+k*.68,.10,.42,.5,.03,(140,92,56),'wood',2)
            w.box(x,2.5,0,1.55,.2,.14,trim,'stone',1);continue
        w.window(x,y,1.35,1.45,0,FRAME_W if rnd(seed,'f')<.6 else FRAME_D,2,trim)
        w.box(x,y+.98,0,1.8,.10,.14,trim,'stone',1);w.box(x,y+1.12,0,.5,.2,.10,trim,'stone',2)
        for e in(-1,1):w.box(x+e*.86,y,0,.14,1.8,.10,trim,'stone',2)
        if rnd(seed,i,'ac')<.22:w.ac(x+1.35,y+.55)
    if ay:                                                                       # айван: резные столбы, балка, навес
        aw=min(w.W*.62,6.6);x0=xs[n//2]
        w.box(x0,.14,0,aw,.28,2.3,(186,176,160),'stone',1,True);w.box(x0,3.02,0,aw+.5,.12,2.65,(142,72,46) if rnd(seed,'r')<.5 else (70,96,112),'metal',1);w.box(x0,2.84,2.12,aw,.22,.18,(116,72,42),'wood',1)
        k=4 if aw>5 else 3
        for i in range(k):
            x=x0-aw/2+.25+i*(aw-.5)/(k-1);w.box(x,1.55,2.13,.15,2.5,.15,(128,82,48),'wood',1,True);w.box(x,.46,2.06,.30,.32,.30,(104,64,38),'wood',2);w.box(x,2.62,2.08,.26,.22,.26,(104,64,38),'wood',2)
        for i in range(int(aw/.6)):w.box(x0-aw/2+.3+i*.6,2.98,0,.07,.10,2.7,(116,72,42),'wood',2)
    w.box(-w.W/2+.1,w.H/2,.05,.11,w.H-.3,.11,(200,202,204),'metal',2)              # водосток
    if front:w.box(0,2.72+ .35*0,.03,w.W*.98,.05,.05,(222,178,50),'metal',2)       # жёлтая газовая труба
def main():
    by=collections.defaultdict(list)
    for i,n in enumerate(own):
        a=n.split('/')
        if len(a)>2 and a[1] in('DetailedBuildings','Buildings','Landmarks'):by[a[0]+'/'+a[2]].append(i)
    sz=np.sqrt(np.stack([(P[:,[i,i+4,i+8]]**2).sum(1) for i in range(3)],1));N,L,S_=graph();TT=cKDTree(np.concatenate([np.linspace(N[l[0]-1],N[l[1]-1],8) for l in L]));gone=[];cnt=collections.Counter();recol={};spots=[];doubles=[]
    fr=np.flatnonzero(np.array([(':' in o or P[i,19]>0) and 'daraxt' not in o and '_yer' not in o for i,o in enumerate(own)])&(ct.top>3)&(ct.low<1.5)&(ct.area>3)&(P[:,16]==0))
    F=[Polygon(p) for p in ct.poly[fr]];FT=shapely.STRtree(F)                    # тела домов друга
    skip={h['id'] for h in replaced()}                 # эти дома строит blocks.py
    for name,v in by.items():
        if name in skip:continue
        v=np.array(v);s=sz[v];big_=[Polygon(ct.poly[i]) for i in v if ct.top[i]>2.2 and s[np.where(v==i)[0][0]].max()>3]
        if big_:
            hullv=unary_union(big_).convex_hull;near=[F[j] for j in FT.query(hullv,'intersects')]
            if near and hullv.area>8 and unary_union(near).intersection(hullv).area>.3*hullv.area:
                gone+=v.tolist();cnt['старая оболочка на доме друга']+=1;doubles.append((name,round(hullv.centroid.x),round(hullv.centroid.y)));continue
        vert=np.abs(P[v,5])/np.maximum(s[:,1],1e-6)>.98
        if not re.search(r'/(Bldg_\d+|s\d+_b\d+)$',name):continue
        wall=v[vert&(np.abs(s[:,2]-.3)<.12)&(s[:,1]>3.2)&(s[:,0]>1.5)&(P[v,16]==0)&(ct.low[v]<1.2)]
        if not len(wall):
            gone+=v.tolist();cnt['обломки убраны']+=1;continue                       # от спрятанного дома остались висеть отдельные детали
        H=float(np.median(sz[wall,1]));roof=v[(s.max(1)>4)&~np.isin(v,wall)];foot=unary_union([Polygon(ct.poly[i]).buffer(.05) for i in roof]+[Polygon(ct.poly[i]).buffer(.2) for i in wall]);seed=name;multi=H>7.6
        keep=set(wall.tolist())|{int(i) for i in v if (s[np.where(v==i)[0][0]].max()>4 and ct.low[i]>H-1.6)}
        gone+=[int(i) for i in v if int(i) not in keep];floors=max(1,round((H-.3)/3.15));style=0 if floors<=8 and rnd(seed,'s')<.62 else 1
        col=[STONE,CREAM,SAND][int(rnd(seed,'w')*3)] if style==0 else WHITE
        if not multi:col=[(236,228,208),(228,214,186),(222,226,222),(238,236,228),(224,204,176)][int(rnd(seed,'w')*5)]
        Ws=[];W0=unary_union([Polygon(ct.poly[i]).buffer(.45,join_style='mitre') for i in wall]);shell=unary_union([Polygon(p.exterior) for p in polys(W0)]).buffer(-.45,join_style='mitre')
        for i in wall:
            recol[int(i)]=lin(col);c=P[i,[3,7,11]].astype(float);u=P[i,[0,4,8]]/sz[i,0];n=P[i,[2,6,10]]/sz[i,2];u[1]=n[1]=0;u/=np.linalg.norm(u);n/=np.linalg.norm(n)
            q=c[[0,2]];g=sum(shell.contains(Point(q+n[[0,2]]*d)) for d in(.5,1.,2.))-sum(shell.contains(Point(q-n[[0,2]]*d)) for d in(.5,1.,2.));cnt['сторона не ясна']+=g==0
            if g==0:                                                            # контур не замкнут: наружу = прочь от середины крыши
                m=np.array((shell if not shell.is_empty and shell.area>9 else foot.convex_hull).centroid.coords[0]);g=1 if (q-m)@n[[0,2]]<0 else -1
            if g>0:n=-n
            u=np.cross([0,1,0],n);Ws.append(Wall(np.array([*(c+n*(sz[i,2]/2))]),u,n,sz[i,0],sz[i,1],float(ct.low[i])))
        big=max(w.W for w in Ws);dist=[TT.query((w.c+w.n*4)[[0,2]])[0] for w in Ws];cand=[j for j,w in enumerate(Ws) if w.W>big*.55];f=min(cand,key=lambda j:dist[j])
        for j,w in enumerate(Ws):
            if multi or w.H>6:tall(w,max(2,round((w.H-.3)/3.15)),style,w.W>big*.55 or w.W>22,j==f)
            else:low(w,j==f,seed,col)
        cnt['многоэтажных' if multi else 'одноэтажных']+=1;spots.append(foot.buffer(1.8))
    print(doubles[:12]);print(dict(cnt),'новых деталей',new,'убрано',len(gone));gone=np.array(gone)
    T=cKDTree(P[gone][:,[3,7,11]]);rk=np.array(sorted(recol));RT=cKDTree(P[rk][:,[3,7,11]]);RC=np.array([recol[i] for i in rk])
    src=DST/'assets/map';names=set(json.load(open(src/'index.json'))['chunks'])|{'%d_%d'%k[0] for k in rows}
    byc=collections.defaultdict(list)
    for k,r in rows.items():byc['%d_%d'%k[0]].append((k,np.array(r,'<f4')))
    ix=json.load(open(src/'index.json'))
    for n in names:
        f=src/f'{n}.nvm';org=np.zeros(3) if n=='big' else np.array([int(n.split('_')[0])*64.,0,int(n.split('_')[1])*64.]);out=bytearray();g2=0;sol=np.zeros((0,16),'<f4');ch=n in byc
        if f.exists():
            b=f.read_bytes();g,ns=struct.unpack_from('<2I',b,4);o=12
            for _ in range(g):
                h=struct.unpack_from('<4I',b,o);r=np.frombuffer(b,'<f4',h[3]*16,o+16).reshape(-1,16).copy();o+=16+h[3]*64;c=r[:,[3,7,11]].astype(float)+org;q=T.query(c,distance_upper_bound=.01)[0]<.01;d,j=RT.query(c,distance_upper_bound=.01);m=d<.01;r[np.ix_(m,[12,13,14])]=RC[j[m]];ch|=bool(q.any() or m.any());r=r[~q]
                if len(r):out+=struct.pack('<4I',*h[:3],len(r))+r.tobytes();g2+=1
            sol=np.frombuffer(b,'<f4',ns*16,o).reshape(-1,16);q=T.query(sol[:,[3,7,11]].astype(float)+org,distance_upper_bound=.01)[0]<.01 if ns else np.zeros(0,bool);sol=sol[~q]
        if not ch:continue
        for k,r in byc.get(n,[]):out+=struct.pack('<4I',*k[1:],len(r))+r.tobytes();g2+=1
        e=solids.get(tuple(int(v) for v in n.split('_')) if n!='big' else None,[]);sol=np.concatenate([sol,np.array(e,'<f4').reshape(-1,16)]);f.write_bytes(b'NVM1'+struct.pack('<2I',g2,len(sol))+bytes(out)+sol.astype('<f4').tobytes());ix['chunks'].setdefault(n,1)
    json.dump(ix,open(src/'index.json','w'))
    # кондиционеры, балконы, тарелки и трубы старого генератора на этих домах, люки и заплатки под новой улицей
    d=json.load(open(ROOT/'assets/map/details.json'));R=np.frombuffer((ROOT/'assets/map/details.nvd').read_bytes(),'<f4').reshape(-1,8);U=unary_union(spots);shapely.prepare(U);import pickle;street=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'))['street'];shapely.prepare(street);o={};B=bytearray()
    for n,(a,k) in d['chunks'].items():
        r=R[a//32:a//32+k];m=shapely.contains_xy(U,r[:,1],r[:,3])&np.isin(r[:,0],(0,1,2,8))|shapely.contains_xy(street,r[:,1],r[:,3])&np.isin(r[:,0],(5,6,7));r=r[~m];o[n]=[len(B),len(r)];B+=r.tobytes()
    d['chunks']=o;(DST/'assets/map/details.nvd').write_bytes(bytes(B));json.dump(d,open(DST/'assets/map/details.json','w'),ensure_ascii=False,separators=(',',':'));print('деталей осталось',len(B)//32,round(time.time()-t0),'с')
main()
