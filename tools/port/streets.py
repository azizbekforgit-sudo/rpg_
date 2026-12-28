#!/usr/bin/env python3
"""Улицы одним контуром. Запуск последним: export_map.py -> districts.py -> streets.py.
  python tools/port/streets.py
Читает road_graph.json, signals.json и готовые куски assets/map, assets/districts.
Пишет assets/streets/*.nvs (сетка куска 64 м), index.json, cut.json (что снять с карты) и moved.json (деревья, фонари, столбы).
Правило: внутри контура проезжей части не бывает ничего, кроме асфальта и разметки."""
import sys,json
for _s in (sys.stdout,sys.stderr):_s.reconfigure(encoding="utf-8",errors="replace")
import json,math,struct,pathlib,collections,time,os
import numpy as np, cv2, shapely
from shapely import Polygon,LineString,Point,MultiPolygon,STRtree,box
from shapely.ops import unary_union
from scipy import ndimage
from scipy.spatial import cKDTree
ROOT=pathlib.Path(__file__).resolve().parents[2];sys.path.insert(0,str(ROOT/'tools/port/streets_lib'))
from raster import City,load,graph,srgb,GREEN_TOP,GREEN_MIN,cells,C as CELL
OUT=ROOT/'assets/streets';S=.28;Y=.168          # высота асфальта = высота графа дорог (0,6 studs)
CURB_H,CURB_W=.15,.18; LAWN,WALK={2:3.0,1:1.8,0:2.6},{2:3.0,1:2.2,0:2.2}; TACTW,REDW=.5,2.0; EDGE=.08; R_CORNER={2:7.,1:5.,0:3.}
WALK_Y=Y+.135; LAWN_Y=Y+.115; CH=64.
ASPH,WALKK,LAWNK,CURBK,PAINT,SKIRT,TACT,REST,PIT,YEL=range(10)
def polys(g,a=0.):
    if g.is_empty:return []
    if g.geom_type=='Polygon':return [g] if g.area>a else []
    return [p for q in getattr(g,'geoms',[]) for p in polys(q,a)]
def buf(g,d,j='round',cap='flat',q=6):return shapely.buffer(g,d,join_style=j,cap_style=cap,quad_segs=q)
def closing(g,r):return buf(buf(g,r),-r)
def opening(g,r):return buf(buf(g,-r),r)
def mask_poly(m,ox,oz,c,smin):
    cs,h=cv2.findContours(m.astype(np.uint8),cv2.RETR_CCOMP,cv2.CHAIN_APPROX_SIMPLE);out=[]
    if h is None:return shapely.MultiPolygon()
    for i,q in enumerate(cs):
        if h[0][i][3]>=0 or len(q)<3:continue
        ring=lambda q:(q[:,0,:]+.5)*c+(ox,oz);holes=[];k=h[0][i][2]
        while k>=0:
            if len(cs[k])>2:holes.append(ring(cs[k]))
            k=h[0][k][0]
        p=Polygon(ring(q),holes).buffer(0).simplify(.6)
        if p.area>smin:out.append(p)
    return unary_union(out)
def islands(road,N,L):
    """бетонные островки перекрёстков со светофором: асфальт между съездом и прямой дорогой, где никто не едет, и место под столбом, который иначе стоит посреди полотна"""
    sig=json.load(open(ROOT/'assets/data/signals.json',encoding='utf-8'));out=[]
    for j in sig['junctions']:
        c=Point(j['x'],j['z']);ways=[];slip=0
        for l in L:
            if not l[0] or l[2]+l[3]==0:continue
            a,b=N[l[0]-1],N[l[1]-1];d=min(math.dist(a,c.coords[0]),math.dist(b,c.coords[0]))
            if d>95:continue
            ways.append(LineString([a,b]).buffer(((l[2]+l[3])*l[4]+l[5])*S/2+.6));slip+=d<48 and l[9].endswith('_link')
        free=road.intersection(c.buffer(65)).difference(unary_union(ways))
        if slip:
            for p in polys(opening(free,1.6),20):
                q=p.minimum_rotated_rectangle;e=np.asarray(q.exterior.coords);w=sorted((math.dist(e[0],e[1]),math.dist(e[1],e[2])))
                if p.centroid.distance(c)<48 and w[1]<4*w[0] and p.buffer(.5).difference(road).area<.5:out.append(p)
        for w in j['ways']:                                                    # столбы: место при постановке хранит pole
            for m,at in([(w['mast'],w['pole'])] if 'mast' in w else [(q,q) for q in w.get('poles',[])]):
                p=Point(at[0],at[1])
                if road.contains(p) and road.boundary.distance(p)>1. and not any(o.distance(p)<1. for o in out):
                    g=[g for g in polys(opening(p.buffer(3.2).intersection(free),.8),5) if g.distance(p)<1.5]
                    out+=sorted(g,key=lambda g:-g.area)[:1]
    return unary_union(out) if out else shapely.MultiPolygon()
def cut_flat(ct,FH,street,gone):
    """что снять с карты: плоское под улицей. drop: номера деталей, rest: их остатки вне улицы [(контур, номер)]"""
    P=ct.P;lawn=ct.k==2;soil=lawn|(P[:,17]==ct.ground)                         # газон и земля: внутри улицы их не бывает, чьи бы ни были
    flat=np.flatnonzero(((ct.top<.40)|lawn&(ct.top<GREEN_TOP)&(ct.area>GREEN_MIN))&(ct.top>-.015)&(ct.h*2<.9)&(P[:,16]!=2));T=STRtree([Polygon(p) if not c else Point(p.mean(0)).buffer(r,quad_segs=8) for p,c,r in zip(ct.poly[flat],ct.fc[flat],ct.rad[flat])])
    flatfr=FH[flat];drop=[];rest=[]
    G=cells(street,128.);GT=STRtree(G);ij=GT.query(T.geometries,'intersects');by=collections.defaultdict(list)
    for i,j in ij.T:by[int(i)].append(int(j))
    for i,js in by.items():
        g=T.geometries[i];
        if not g.is_valid:g=g.buffer(0)
        a=g.area
        if a<1e-4:continue
        d=g
        for j in js:d=d.difference(G[j])
        k=int(flat[i])
        if gone[k]:drop.append(k);continue                                       # старая полоса тротуара: заменена целиком, остатков нет
        if flatfr[i] and ct.top[k]>.2 and not soil[k] and d.area>=a/3:continue    # крыльцо и отмостка дома друга: хотя бы треть вне улицы
        if a<30000 or ct.top[k]>0.12:
            if d.area>a*.985 and not(lawn[k] and a-d.area>GREEN_MIN):continue
            drop.append(k)
            if d.area>.05:rest+=[(p,k) for p in polys(d.simplify(.02),.05)]
        elif ct.top[k]>Y-.03:drop.append(k);rest+=[(p,k) for p in polys(d.simplify(.02),.05)]
    return drop,rest
def main():
    t0=time.time();say=lambda *a:print(round(time.time()-t0,1),*a,flush=True)
    P,cl=load();ct=City(P,cl);N,L,_=graph();OUT.mkdir(parents=True,exist_ok=True)
    for f in OUT.glob('*'):f.unlink()
    # 1. оси и ширины
    from roads2026 import widths;WD=widths(N,L)                                # края асфальта 2026 года: встречные полосы в одном полотне
    seg=collections.defaultdict(list);joint=collections.defaultdict(list);info=[]
    for li,l in enumerate(L):
        if l[4]<3 or l[2]+l[3]==0:continue
        a,b=N[l[0]-1],N[l[1]-1];n=math.hypot(*(b-a))
        if n<.3:continue
        w=((l[2]+l[3])*l[4]+l[5])*S;lv=int(l[6]);lf,rt=WD[li];lt=np.array([b[1]-a[1],a[0]-b[0]])/n;seg[lv].append(buf(LineString([a+lt*(lf-rt)/2,b+lt*(lf-rt)/2]),(lf+rt)/2));info.append((li,lv,a,b,w))
        for e in l[:2]:joint[e].append((lv,2*min(lf,rt) if abs(lf-rt)>.01 else lf+rt,li))
    for e,v in joint.items():
        if len(v)>1:lv=max(q[0] for q in v);w=sorted(q[1] for q in v)[-2];seg[lv].append(Point(N[e-1]).buffer(w/2,quad_segs=6))
    U={lv:unary_union(seg[lv]) for lv in (2,1,0)};big=unary_union([U[2],U[1]]);say('контуры',{k:round(v.area) for k,v in U.items()})
    # 2. дома и стены: дорога сквозь них не идёт
    own=np.load(ROOT/'tools/port/streets_lib/cache/own.npy',allow_pickle=True);green=np.array(['daraxt' in o for o in own])
    tall=~green&(P[:,16]!=2)&(ct.top>2.4)&(ct.low<1.4)&(ct.area>.5)&(P[:,15]>.3)&(np.sqrt(P[:,0]**2+P[:,4]**2+P[:,8]**2)<200)
    from friend import houses;FH=houses(own,P);tall|=FH&(ct.top>.45)&(ct.low<1.4)&(P[:,16]!=2)&(P[:,15]>.3)&(ct.area>.01)
    long=ct.poly[tall];net=shapely.buffer(unary_union([big,U[0]]),14).simplify(1);shapely.prepare(net);cand=shapely.polygons(long);cand=cand[shapely.is_valid(cand)&(shapely.area(cand)>.01)&shapely.intersects(net,cand)];B=buf(unary_union(cand),.04,'mitre').simplify(.03);say('дома',round(B.area))
    # 3. асфальт карты вне графа (карманы, стоянки): остаётся, бордюр их обходит
    x0,z0=np.floor(ct.lo[ct.floor&(ct.area<4e4)].min(0)/256).astype(int);x1,z1=np.ceil(ct.hi[ct.floor&(ct.area<4e4)].max(0)/256).astype(int);q=.5;n=512
    K=np.zeros(((z1-z0)*n,(x1-x0)*n),np.uint8);H=np.zeros(K.shape,np.float32)
    for x in range(x0,x1):
        for z in range(z0,z1):
            k,s,o,h,i=ct.tile(x,z);sl=np.s_[(z-z0)*n:(z-z0+1)*n,(x-x0)*n:(x-x0+1)*n];K[sl]=k[::2,::2];H[sl]=h[::2,::2];ct.cache.clear()
    ox,oz=x0*256.,z0*256.
    m=np.zeros(K.shape,np.uint8)
    def draw(g,im,v=1):
        for p in polys(g):
            f=lambda r:np.round((np.asarray(r.coords)-(ox,oz))/q-.5).astype(np.int32);cv2.fillPoly(im,[f(p.exterior)]+[f(r) for r in p.interiors],v)
    allr=unary_union([big,U[0]]);draw(allr.buffer(1.2),m);near=np.zeros(K.shape,np.uint8);draw(big.buffer(16),near)
    ex=((K==1)&(m==0)&(near>0)).astype(np.uint8);ex=cv2.morphologyEx(ex,cv2.MORPH_OPEN,np.ones((9,9),np.uint8));extra=mask_poly(ex,ox,oz,q,40);extra=buf(extra,1.6).intersection(big.buffer(16));say('карманы',round(extra.area))
    plaza=cv2.morphologyEx(((K==4)&(H<.5)&(H>.05)).astype(np.uint8),cv2.MORPH_OPEN,np.ones((21,21),np.uint8));plaza=mask_poly(plaza,ox,oz,q,300);say('площади',round(plaza.area))
    # 4. контур проезжей части: closing скругляет углы перекрёстков
    c2=closing(unary_union([big,extra.difference(B.buffer(1))]),6.);gaps=c2.difference(unary_union([big,extra]))
    med=[]                                                                    # разделительные: длинные узкие щели между встречными
    for p in polys(gaps,12):
        r=shapely.minimum_rotated_rectangle(p);cs=np.asarray(r.exterior.coords);a=sorted((math.dist(cs[0],cs[1]),math.dist(cs[1],cs[2])))
        if a[1]>14 and p.area/a[1]<7 and p.area/a[1]>.7:
            e=opening(p.buffer(-.05),.35);med+=[g for g in polys(e,5)]
    med=MultiPolygon()                                                        # 2026: зелёной полосы посередине нет, щель между встречными это асфальт
    say('разделительных',len(polys(med)),round(med.area))
    yard=closing(U[0],2.5).difference(B.buffer(.35));yard=unary_union([g for g in polys(opening(yard,1.0),20)])
    road=unary_union([c2.difference(B.buffer(.3)),yard]);road=closing(road,1.2).difference(B.buffer(.3)).difference(med)
    road=unary_union([p for p in polys(shapely.make_valid(road.simplify(.05)),25)]);isl=islands(road,N,L);road=road.difference(isl);say('островки',len(polys(isl)),round(isl.area));main_=c2.difference(med).difference(isl).difference(B.buffer(.3));say('проезжая часть',round(road.area))
    sig=json.load(open(ROOT/'assets/data/signals.json',encoding='utf-8'));ZB=[]
    for x,z,yaw,w in (q[:4] for q in sig['zebras']):
        r_=np.array([math.cos(yaw),-math.sin(yaw)]);c_=np.array([x,z]);ZB.append(buf(LineString([c_-r_*(w/2+1),c_+r_*(w/2+1)]),2.2))
    pas=unary_union(ZB).intersection(med);med=med.difference(pas);road=unary_union([road,pas.buffer(.01)]);med=med.difference(road.buffer(.001)).simplify(.02);say('проходы в островах',round(pas.area))
    # 5. полоса вдоль больших улиц: бордюр, газон, тротуар
    solid=unary_union([road,med]);keepout=unary_union([B.buffer(.4),solid.buffer(CURB_W)])
    s2=buf(closing(unary_union([U[2],extra]),6),CURB_W+LAWN[2]+WALK[2]);s1=buf(closing(U[1],5),CURB_W+LAWN[1]+WALK[1])
    band=unary_union([s2,s1,isl]).difference(keepout)
    l2=buf(closing(unary_union([U[2],extra]),6),CURB_W+LAWN[2]);l1=buf(closing(U[1],5),CURB_W+LAWN[1])
    lawn=unary_union([l2,l1]).difference(unary_union([keepout,isl]))
    deg=collections.Counter();                                                 # у перекрёстков и зебр газона нет
    sig=json.load(open(ROOT/'assets/data/signals.json',encoding='utf-8'));Z=[(z[0],z[1],z[2],z[3]) for z in sig['zebras']]
    cuts=[Point(N[e-1]).buffer(max(q[1] for q in v)/2+8) for e,v in joint.items() if len(v)>2 and max(q[0] for q in v)>0]
    zl=[]
    for x,z,yaw,w in Z:
        f=np.array([-math.sin(yaw),-math.cos(yaw)]);r=np.array([-f[1],f[0]]);c=np.array([x,z]);zl.append(LineString([c-r*(w/2+9),c+r*(w/2+9)]));cuts.append(buf(zl[-1],2.6))
    lawn=lawn.difference(unary_union(cuts)).difference(buf(plaza,-1));lawn=unary_union(polys(opening(lawn,.5),6))
    walk=band.difference(lawn);walk=unary_union(polys(opening(walk,.4),4));say('газон',round(lawn.area),'тротуар',round(walk.area))
    # 5б. дворовые улицы: те же полосы кольцами от общего контура, а не от связи к связи. Только там, где тротуар уже был
    old=np.array([('ext_' in o or 'xd_' in o) and 'Details/Sidewalks' in o for o in own])&(ct.top<.45);oldc=np.array(['Details/RoadMarks' in o for o in own])&(ct.top>.3)&(ct.top<.4)&(np.minimum(np.linalg.norm(P[:,[0,4,8]],axis=1),np.linalg.norm(P[:,[2,6,10]],axis=1))<.3)
    PR=closing(unary_union([g if g.is_valid else g.buffer(0) for g in shapely.polygons(ct.poly[old])]),5.).buffer(.2)
    y0=closing(unary_union([U[0],yard]),2.5);yr=lambda d:buf(y0,d);free=lambda g:g.difference(keepout).difference(band).intersection(PR)
    a0,a1,a2,a3=CURB_W+LAWN[0],CURB_W+LAWN[0]+WALK[0],CURB_W+LAWN[0]+WALK[0]+TACTW,CURB_W+LAWN[0]+WALK[0]+TACTW+REDW
    ylawn=unary_union(polys(opening(free(yr(a0)).difference(unary_union(cuts)),.45),5));yall=unary_union(polys(opening(free(yr(a3)),.4),4));ylawn=ylawn.intersection(yall)
    bigred=unary_union([s2,s1]);bigred=unary_union(polys(opening(free(buf(bigred,REDW)).difference(yr(a3)),.4),4))
    tact=yall.intersection(yr(a2)).difference(yr(a1)).difference(ylawn);red=unary_union([yall.difference(yr(a2)).difference(ylawn),bigred]);red=unary_union(polys(opening(red,.25),1.5))
    lawn=unary_union([lawn,ylawn]);band=unary_union([band,yall,bigred]);band=closing(band,.03).difference(keepout).simplify(.03);lawn=lawn.simplify(.03).intersection(band);red=red.simplify(.03);tact=tact.simplify(.03);walk=unary_union(polys(band.difference(lawn),.5));say('дворы: газон',round(ylawn.area),'тротуар',round(yall.area-ylawn.area),'красная лента',round(red.area))
    street=unary_union([solid.buffer(CURB_W),band]);nearold=shapely.dwithin(allr,shapely.points(P[:,[3,11]]),12.);gone=(old|oldc)&nearold
    # 6. что снять с карты: плоское под улицей. Частично попавшее режется, остаток уходит в сетку (cut_flat)
    drop,rest=cut_flat(ct,FH,street,gone)
    say('плоских снято',len(drop),'остатков',len(rest))
    # 7. стоячее на проезжей части
    carriage=road;edge=carriage.boundary
    np.save(ROOT/'tools/port/streets_lib/cache/drop.npy',np.array(drop));import pickle;pickle.dump(dict(road=road,med=med,walk=walk,lawn=lawn,street=street,band=band,rest=rest,red=red,tact=tact,U=U,zl=zl,info=info,B=B,main=main_,extra=extra),open(ROOT/'tools/port/streets_lib/cache/street.pkl','wb'));say('ГОТОВО 1')
if __name__=='__main__':main()
