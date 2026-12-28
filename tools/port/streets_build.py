#!/usr/bin/env python3
"""Второй шаг улиц: из контуров (street.pkl) сетка, разметка, бордюры; карта чистится, столбы переезжают к бордюру, деревья сажаются рядами."""
import sys,json
for _s in (sys.stdout,sys.stderr):_s.reconfigure(encoding="utf-8",errors="replace")
import json,math,struct,pathlib,collections,time,pickle,random
import numpy as np, shapely
from shapely import Polygon,LineString,Point,STRtree,box
from shapely.ops import unary_union
from scipy.spatial import cKDTree
sys.path.insert(0,str(pathlib.Path(__file__).parent));import streets as SS
from streets import *
from raster import City,load,graph,srgb
import shapely.ops
from roads2026 import twins
t0=time.time();say=lambda *a:print(round(time.time()-t0,1),*a,flush=True)
D=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'));P,cl=load();ct=City(P,cl);N,L,_=graph();own=np.load(ROOT/'tools/port/streets_lib/cache/own.npy',allow_pickle=True)
road,med,walk,lawn,band,U=(D[k] for k in('road','med','walk','lawn','band','U'));solid=unary_union([road,med])
# направление ближней большой улицы: по нему лежит плитка
A=[];ang=[]
for li,lv,a,b,w in D['info']:
    if lv==0:continue
    n=math.hypot(*(b-a));k=max(2,int(n/4)+1)
    for t in np.linspace(0,1,k):A.append(a+(b-a)*t);ang.append(math.atan2(b[1]-a[1],b[0]-a[0])%math.pi)
AT=cKDTree(np.array(A));ang=np.array(ang)
M=collections.defaultdict(lambda:[[],[],[],[],[],0])                       # кусок -> pos,nrm,uv,col,idx,n
LIN=lambda c:tuple(((v/255/12.92) if v/255<=.04045 else ((v/255+.055)/1.055)**2.4) for v in c)
COL={ASPH:LIN((62,62,66)),WALKK:LIN((186,178,164)),LAWNK:LIN((92,112,52)),CURBK:LIN((214,211,203)),PAINT:LIN((232,230,223)),SKIRT:LIN((140,128,106)),TACT:LIN((214,170,48)),PIT:LIN((96,78,58)),YEL:LIN((222,182,64))}
def put(key,pos,nrm,uv,kind,idx,col=None):
    m=M[key];n=len(pos);c=np.empty((n,4),'f4');c[:,:3]=COL[kind] if col is None else col;c[:,3]=(kind+.5)/16
    m[0].append(np.asarray(pos,'f4'));m[1].append(np.broadcast_to(np.asarray(nrm,'f4'),(n,3)));m[2].append(np.asarray(uv,'f4'));m[3].append(c);m[4].append(np.asarray(idx,'u4')+m[5]);m[5]+=n
def flat(g,y,kind,col=None,rot=False):
    g=shapely.segmentize(g,24.) if kind in(ASPH,) else g
    a,b,c,d=g.bounds if not g.is_empty else (0,0,0,0)
    ps=polys(g,1e-3);T=STRtree(ps) if ps else None
    if not ps:return
    for i in range(int(a//CH),int(c//CH)+1):
        for k in range(int(b//CH),int(d//CH)+1):
            bx=box(i*CH-.01,k*CH-.01,i*CH+CH+.01,k*CH+CH+.01);pos=[];ix=[];n=0
            for j in T.query(bx):
                q=ps[j].intersection(bx) if not bx.contains(ps[j]) else ps[j]
                for p in polys(q,2e-3):
                    for t in shapely.constrained_delaunay_triangles(p).geoms:
                        v=np.asarray(t.exterior.coords)[:3,:2]
                        if (v[1,0]-v[0,0])*(v[2,1]-v[0,1])-(v[1,1]-v[0,1])*(v[2,0]-v[0,0])<0:v=v[::-1]   # в плоскости x,z: видно сверху (Godot: по часовой)
                        pos.append(v)
            if not pos:continue
            v=np.concatenate(pos);u,inv=np.unique(np.round(v,3),axis=0,return_inverse=True);inv=inv.ravel()
            if rot:                                                        # у каждого треугольника свой угол: вершины не сливаем
                mid=v.reshape(-1,3,2).mean(1);an=np.repeat(ang[AT.query(mid)[1]],3);an=np.round(an/.02)*.02;uv=np.column_stack([v[:,0]*np.cos(an)+v[:,1]*np.sin(an),-v[:,0]*np.sin(an)+v[:,1]*np.cos(an)])
                put((i,k),np.column_stack([v[:,0]-i*CH,np.full(len(v),y),v[:,1]-k*CH]),(0,1,0),uv,kind,np.arange(len(v)),col)
            else:put((i,k),np.column_stack([u[:,0]-i*CH,np.full(len(u),y),u[:,1]-k*CH]),(0,1,0),u,kind,inv,col)
flat(road,Y,ASPH);say('асфальт');flat(walk.difference(D['red']),WALK_Y,WALKK,rot=True);flat(D['red'].intersection(walk),WALK_Y,REST,col=LIN((150,72,58)));flat(lawn,LAWN_Y,LAWNK);flat(med.buffer(-CURB_W),LAWN_Y,LAWNK);say('тротуар и газон')
# жёлтая тактильная полоса посередине тротуара больших улиц
mid=buf(U[2],CURB_W+LAWN[2]+WALK[2]*.5+.2).difference(buf(U[2],CURB_W+LAWN[2]+WALK[2]*.5-.2)).intersection(shapely.buffer(walk,-.35));flat(unary_union(polys(mid,.8)+polys(D['tact'].intersection(walk),.3)),WALK_Y+.004,TACT,rot=True)
rg=collections.defaultdict(list)
for p,k in D['rest']:rg[(round(float(ct.top[k]),2),tuple(np.round(P[k,12:15],3)))].append(p)
for (y,c),ps in rg.items():flat(shapely.MultiPolygon([q for p in ps for q in polys(p)]) if len(ps)>1 else ps[0],y,REST,col=c)
say('остатки',len(D['rest']))
# бордюры
prepb=shapely.prepared.prep(band);Zl=STRtree(D['zl'])
def strips(ring,width,yf,kind,close=True):
    """лента вдоль кольца наружу: yf(точки, нормали) -> список профилей [(вынос, высота)]"""
def ringpts(r,step=7.):
    r=LineString(r.coords);add=[]
    for q in Zl.query(r,'intersects'):                                       # у зебры точки чаще: здесь бордюр опускается
        x=r.intersection(D['zl'][q])
        for g in getattr(x,'geoms',[x]):
            if g.geom_type=='Point':e=r.project(g);add+=[e-2.6,e-1.5,e+1.5,e+2.6]
    g=shapely.segmentize(r,step)
    if add:
        ds=sorted(set([r.project(Point(c)) for c in g.coords]+[a%r.length for a in add]));g=LineString([r.interpolate(q) for q in ds]+[Point(r.coords[0])])
    v=np.asarray(g.coords)[:,:2];v=v[:-1];d=np.roll(v,-1,0)-v;l=np.hypot(*d.T);v=v[l>.02];d=np.roll(v,-1,0)-v;l=np.hypot(*d.T)[:,None];d/=np.maximum(l,1e-6)
    n=np.column_stack([d[:,1],-d[:,0]]);a=n+np.roll(n,1,0);a/=np.maximum(np.hypot(*a.T)[:,None],1e-6);k=1/np.maximum((a*n).sum(1),.5);return v,a*k[:,None],np.concatenate([[0],np.cumsum(l[:-1,0])])
def ribbon(v,out,s,prof,kind,skip=None,col=None):
    """prof: [(вынос (n,), высота (n,))]; грани между соседними"""
    n=len(v)
    if n<3:return
    j=(np.arange(n)+1)%n;su=np.append(s,s[-1]+1.)
    for (o0,y0),(o1,y1) in zip(prof,prof[1:]):
        a=np.column_stack([v[:,0]+out[:,0]*o0,np.broadcast_to(y0,n),v[:,1]+out[:,1]*o0]);b=np.column_stack([v[:,0]+out[:,0]*o1,np.broadcast_to(y1,n),v[:,1]+out[:,1]*o1])
        q=np.stack([a,a[j],b[j],b],1);e1=q[:,1]-q[:,0];e2=q[:,3]-q[:,0];nr=np.cross(e2,e1);ln=np.linalg.norm(nr,axis=1);ok=ln>1e-6
        if skip is not None:ok&=~skip
        nr=nr/np.maximum(ln,1e-9)[:,None];h=np.sqrt((o1-o0)**2+(np.asarray(y1)-np.asarray(y0))**2)*np.ones(n)
        up=nr[:,1]<-1e-3;                                                  # всегда лицом вверх или к дороге
        key=np.floor(q[:,0][:,[0,2]]/CH).astype(int)
        for c in {tuple(k) for k in key[ok]}:
            m=ok&(key==c).all(1);z=q[m]-(c[0]*CH,0,c[1]*CH);nn=nr[m];f=up[m];k=len(z);ix=np.arange(k)[:,None]*4+np.array([0,1,2,0,2,3]);ix2=np.arange(k)[:,None]*4+np.array([0,2,1,0,3,2])
            uv=np.stack([np.stack([s[m],0*s[m]],1),np.stack([su[1:][m],0*s[m]],1),np.stack([su[1:][m],h[m]],1),np.stack([s[m],h[m]],1)],1).reshape(-1,2)
            nn=np.where(f[:,None],-nn,nn);put(c,z.reshape(-1,3),np.repeat(nn,4,0),uv,kind,np.where(f[:,None],ix2,ix).ravel(),col)
def ground(v,o,d=.9):x=v+o*d;k,s_,ob,h,i=ct.at(x[:,0],x[:,1]);return np.where(k==0,0.,h)
meters=collections.Counter()
for body,ismed in((road,False),(med,True)):
    for p in polys(body,3):
        p=shapely.geometry.polygon.orient(p,-1.)
        for r in [p.exterior]+list(p.interiors):
            v,o,s=ringpts(r)
            if len(v)<4:continue
            o=-o if False else o
            t=shapely.points(v+o*.35);inside=shapely.contains(p,t)
            if inside.mean()>.5:o=-o;t=shapely.points(v+o*.35)
            if ismed:                                                       # остров: бордюр внутрь острова
                h=np.full(len(v),CURB_H);ribbon(v,-o,s,[(0.,np.full(len(v),Y)),(.02,Y+h),(CURB_W,Y+h),(CURB_W+.01,np.full(len(v),LAWN_Y))],CURBK);meters['остров']+=s[-1];continue
            hb=shapely.intersects(band,shapely.points(v+o*(CURB_W+.12)));hm=shapely.intersects(med,t);
            zd=np.full(len(v),9.);qi=Zl.query_nearest(shapely.points(v),max_distance=6,return_distance=True);zd[qi[0][0]]=qi[1]
            h=np.where(hb,CURB_H,.03);h=np.where(hb&(zd<2.6),np.clip((zd-1.5)/1.1,0,1)*(CURB_H-.015)+.015,h)
            gr=np.minimum(ground(v,o),Y+.02);gr=np.where(hb,WALK_Y-.03,gr)
            ribbon(v,o,s,[(0.,np.full(len(v),Y)),(.02,Y+h),(CURB_W,Y+h)],CURBK,skip=hm|~hb)
            near=shapely.intersects(road,shapely.points(v+o*.72));gr=np.minimum(gr,Y-.012);ribbon(v,o,s,[(0.,np.full(len(v),Y-.004)),(np.where(near,.02,.7),gr)],SKIRT,skip=hm|hb);meters['бордюр' if hb.mean()>.5 else 'двор']+=s[-1]
say('бордюры, м',{k:round(v) for k,v in meters.items()})
for p in polys(band,3):                                                      # наружный край полосы: поребрик и скат до земли
    for r in [p.exterior]+list(p.interiors):
        v,o,s=ringpts(r)
        if len(v)<4:continue
        t=shapely.points(v+o*.3)
        if shapely.contains(p,t).mean()>.5:o=-o;t=shapely.points(v+o*.3)
        sk=shapely.intersects(solid,shapely.points(v+o*.25));gr=ground(v,o,.8);gr=np.where(gr>.36,WALK_Y,gr)
        ribbon(v,o,s,[(-.02,np.full(len(v),WALK_Y+.02)),(EDGE,np.full(len(v),WALK_Y+.02)),(EDGE+.5,np.minimum(gr,WALK_Y+.02))],CURBK,skip=sk|(np.abs(gr-WALK_Y)<.015))
say('край тротуара')
# разметка: цепочки связей без развилок, чтобы штрихи шли без сбоя
deg=collections.defaultdict(list)
for li,lv,a,b,w in D['info']:
    if lv:deg[L[li][0]].append(li);deg[L[li][1]].append(li)
alldeg=collections.Counter(e for li,lv,a,b,w in D['info'] for e in L[li][:2]);wide=collections.defaultdict(float)
for li,lv,a,b,w in D['info']:
    for e in L[li][:2]:wide[e]=max(wide[e],w)
lk=lambda li:(L[li][2],L[li][3],L[li][4],L[li][5]);used=set();chains=[]
for li,lv,a,b,w in D['info']:
    if lv==0 or li in used:continue
    used.add(li);ch=[L[li][0],L[li][1]]
    for end in(1,0):
        while True:
            e=ch[-1] if end else ch[0];nx=[q for q in deg[e] if q not in used and lk(q)==lk(li) and (L[q][0]==e if end else L[q][1]==e)]
            if len(nx)!=1 or len(deg[e])>2:break
            used.add(nx[0]);f=L[nx[0]][1] if end else L[nx[0]][0];ch=ch+[f] if end else [f]+ch
    chains.append((lk(li),lv,ch,li))
J=unary_union([Point(N[e-1]).buffer(wide[e]/2+4.5) for e in alldeg if alldeg[e]>2 and e in deg and sum(1 for _ in deg[e])!=2 or len(deg.get(e,[]))>2]+[buf(z,3.6) for z in D['zl']])
paint=[];yel=[];TW=twins(N,L)
def axis(ch,ids):
    """середина между встречными полотнами: точка за точкой, поэтому линия не прыгает на стыках"""
    opp=[LineString([N[L[j][0]-1],N[L[j][1]-1]]) for j in {TW[i][2] for i in ids}];opp=unary_union(opp);out=[]
    for e in ch:
        p=Point(N[e-1]);q=shapely.ops.nearest_points(opp,p)[0]
        if 2.<p.distance(q)<16.:out.append(((p.x+q.x)/2,(p.y+q.y)/2))
    return LineString(out) if len(out)>1 else None
def off(line,d):return line if abs(d)<.01 else shapely.offset_curve(line,d,join_style='mitre')
def dash(g,on,gap):
    out=[]
    for l in ([g] if g.geom_type=='LineString' else g.geoms):
        s=0.
        while s<l.length:out.append(shapely.ops.substring(l,s,min(l.length,s+on)));s+=on+gap
    return [q for q in out if q.length>.3]
pairs={}
for li,lv,a,b,w in D['info']:pairs[L[li][0],L[li][1]]=li
for (f,bk,w,md),lv,ch,first in chains:
    pts=np.array([N[e-1] for e in ch]);line=LineString(pts)
    if line.length<4:continue
    w*=S;md*=S;W=(f+bk)*w+md
    ids=[pairs[k] for k in zip(ch,ch[1:]) if k in pairs];tw=[i for i in ids if i in TW];out=1 if f else -1
    ax=axis(ch,tw) if len(tw)*2>=len(ids) and tw and not(f and bk) else None
    for d in((out*(W/2-.3),) if ax else (-W/2+.3,W/2-.3)):paint+=[buf(off(line,d),.06,'mitre')]
    if ax:paint+=[buf(off(ax,out*.14),.06,'mitre')]                            # двойная осевая: по линии с каждой стороны
    if f and bk:
        if f+bk>=4:paint+=[buf(off(line,d),.06,'mitre') for d in(-.15,.15)] if md<.5 else []
        elif md<.5:paint+=[buf(q,.06) for q in dash(line,3.,3.)]
        cen=[s*(md/2+k*w) for s,n in((1,f),(-1,bk)) for k in range(1,n)]
    else:cen=[(k-(f+bk)/2)*w for k in range(1,f+bk)]
    for d in cen:paint+=[buf(q,.06) for q in dash(off(line,d),3.,6.)]
paint=unary_union(paint).difference(J).intersection(road.buffer(-.1));flat(paint,Y+.006,PAINT);say('разметка, цепочек',len(chains),round(paint.area))
pickle.dump(dict(M={k:v for k,v in M.items()}),open(ROOT/'tools/port/streets_lib/cache/mesh.pkl','wb'))
tot=0;ix={};OUT.mkdir(exist_ok=True)
for (i,k),m in M.items():
    p,n_,u,c=(np.concatenate(m[q]) for q in range(4));q=np.concatenate(m[4]);b=b'NVS1'+struct.pack('<2I',len(p),len(q))+p.tobytes()+u.tobytes()+np.clip(np.round(np.column_stack([c[:,:3]**(1/2.2),c[:,3]])*255),0,255).astype('u1').tobytes()+q.astype('<i4').tobytes()
    (OUT/f'{i}_{k}.nvs').write_bytes(b);ix[f'{i}_{k}']=len(q)//3;tot+=len(b)
json.dump({'chunk':CH,'chunks':ix},open(OUT/'index.json','w'));say('кусков',len(ix),'треугольников',sum(ix.values()),'МБ',round(tot/1e6,1))
